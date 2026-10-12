# rtl_version4 · 代码块解读

> 路径：`LDPC_digital/rtl_version4/`（11 文件 / 1345 行）
> 配套图解：`doc/RTL图解.html` · 频率功耗：`results_v4/v4_ce_fmax_report.md` · 位宽验证：`results_v4/v4_bitwidth_verification_report.md`
> 整理日期：2026-09-28。所有行号对应当前 v4 源码。

---

## 0. 模块总览与调用关系

```
ldpc_board_top（板级顶层，251 行）
 ├─ ldpc_uart_rx (u_rx)          115200 8N1 接收
 ├─ ldpc_uart_tx (u_tx)          发送
 └─ ldpc_fpga_top (u_core)       核心容器，69 行，纯连线
     ├─ ldpc_decoder (u_dec)     FSM + 迭代状态
     │   ├─ ldpc_minsum (u_minsum)   校验侧 Min-Sum，纯组合
     │   └─ ldpc_syndrome (u_syn)    校验方程奇偶，纯组合
     └─ ldpc_mvm (u_mvm)         A2/A5 稀疏加法
共用头文件：ldpc_params.vh（常数）/ ldpc_graph.vh（边表）/ ldpc_clip.vh（饱和函数）
```

数据流一句话：**UART 收 76 字节 → 换算成 38 个 Q4.1 的 lch → FSM 带 6 轮 flooding
（每轮 = A2 求 α → Min-Sum 求 β → A5 求后验）→ hard_bits + syndrome → 8 字节回包。**

---

## 1. `ldpc_params.vh` —— 全局常数（32 行）

```verilog
localparam integer LDPC_N = 38;      // 码长：25 信息位 u + 13 校验位 p
localparam integer LDPC_E = 95;      // 边数 = H_u 70 + H_p 25
localparam integer LDPC_X = 133;     // E + N，mvm 输入宽度
localparam integer LDPC_W = 6;       // 消息位宽，signed Q4.1
localparam integer LDPC_W_ACC = 8;   // 加法宽度 = 消息 + 2 保护位
localparam [2:0] S_IDLE = 3'd0;      // FSM 六状态
localparam [2:0] S_ISSUE_A2 = 3'd1;  S_WAIT_A2 = 3'd2;
localparam [2:0] S_ISSUE_A5 = 3'd3;  S_WAIT_A5 = 3'd4;
localparam [2:0] S_DONE = 3'd5;
```

**解读**
- **Q4.1、W=6**：1 符号 + 4 整数 + 1 小数，粒度 0.5，满量程 +15.5 / −16。0.5 边权只需 `>>>1`，这是不用乘法器的关键。
- **W_ACC=8 的来源**：A2/A5 最多 4 项求和，4×31=124 < 127（8-bit 有符号上界），2 个保护位刚好，不溢出也不浪费。
- 状态编码放在头文件里，decoder 与 board_top（判断 ready 状态）共用。

---

## 2. `ldpc_graph.vh` —— 95 项边表（156 行，自动生成）

三个 function，各管一件事：

### 2.1 `ldpc_chk_deg(chk)` —— 每个校验式的度

```verilog
4'd0..4'd4:  4'd7;   4'd5, 4'd6:  4'd8;   4'd7..4'd10: 4'd7;
4'd11, 4'd12: 4'd8;
```

行重 = H_u 段（6 或 5）+ H_p 段（1 或 2）：row0 是 6+1=7，row5 是 6+2=8……
总和 = 8×7 + 5×8 = **95**，正好是边数。

### 2.2 `ldpc_chk_edge(chk, slot)` —— 校验 c 的第 k 条边 → 全局边号

```verilog
{4'd0, 3'd0}: ldpc_chk_edge = 7'd6;
{4'd0, 3'd1}: ldpc_chk_edge = 7'd24;   // check0 挂着边 6/24/33/36/45/64/70
...
{4'd0, 3'd6}: ldpc_chk_edge = 7'd70;   // 最后一条 = 70，即 H_p 的 p0
```

**关键认知：这不是 ROM。** 输入 `chk/slot` 来自 `for` 循环的编译期常数，Vivado elaborate 时把
case 全部折叠，综合后只剩 `alpha[27]` 这样的 net 名——没有 case 逻辑、没有地址译码。
实测证据（综合报告 + 早期网表 grep）：**RAMB 0、LUTRAM 0、DSP 0，CARRY4 全是进位链**。

边号切分规律：**0–69 = H_u 的 70 个 1，70–94 = H_p 的 25 个 1**。
70–71 → p0、72–73 → p1 …… 92–93 → p11、94 → p12。

### 2.3 `ldpc_h_row(chk)` —— 整行 38 bit 掩码

只被 `ldpc_syndrome.v` 用：`^(hard_bits & row)` 一步算出该行的奇偶。
是边表的"稠密视图"，两份数据由同一个 Python 生成脚本保证一致。

---

## 3. `ldpc_clip.vh` —— 三道饱和防线（57 行）

```verilog
ldpc_clip_msg(v[7:0])     // 8-bit 和 → 6-bit 消息，>31 → 31，<−32 → −32
ldpc_sat_mul2(v[5:0])     // ×2（7-bit 中间量）再饱和：撤销 >>>1 的 0.5 缩放
ldpc_q88_to_q41(v[15:0])  // int16 Q8.8 → Q4.1，四舍五入（+64 后 >>>7）
```

- 为什么**饱和而不是截断**：截断会把大正值回卷成负值（符号翻转），对 LLR 解码是灾难性的；
  饱和只是"钳住"，误差有界。v2 的教训写在了 `ldpc_mvm.v` 头注释里。
- `q88_to_q41`：+2.0（Q8.8 的 512）→ stored 4；±50 → ±31/−32。正负分开处理是为了对称舍入。
- board_top 里有一份**逐行相同**的 `q88_to_q41`（`ldpc_board_top.v:115`），
  属有意复制：board_top 不 include clip.vh，避免头文件依赖传染到顶层。

---

## 4. `ldpc_board_top.v` —— 板级顶层（251 行）

### 4.1 复位：POR 计数 + 两级同步（:34-49）

```verilog
if (por_cnt != 8'hFF) por_cnt <= por_cnt + 8'd1;
rst_meta <= 1'b1;  rst_sync <= rst_meta;
wire rst_all_n = rst_sync & (por_cnt == 8'hFF);
```

外部 `rst_n` 异步复位，经两级触发器同步释放（防亚稳态），再与"计数满 255"相与——
上电后前 5.1 µs 全片保持复位，等时钟稳定。

### 4.2 ce 生成：RTL 使能而非门控时钟（:51-71）

```verilog
assign ce = (ce_cnt == {CE_BITS{1'b0}});   // 每 CE_DIV 拍出 1 拍
```

`CE_DIV==1` 用 generate 直接 `ce=1`（探针档，连计数器都不生成）。
**选 RTL enable 的三个理由**（头注释）：无毛刺、无 CDC、不加 clock buffer；
代价是 ce 要扇出到核心每个寄存器，但本设计核心不大，扇出可接受。
`CE_DIV` 由 tcl 用 verilog define 注入，一次综合出一个档位的比特流。

### 4.3 按键消抖（:94-113）

```verilog
if (key1_n == key_d) db_cnt <= 23'd0;
else if (db_cnt == 23'd4000000) key_d <= key1_n;   // 80 ms @ 50 MHz
wire key1_fall = key_qq & ~key_q;                  // 两拍后取下降沿
```

经典"稳定性计数器"：电平连续保持 80 ms 才认账，再打两拍取下降沿。

### 4.4 收帧组包（:197-213）

```verilog
if (rx_valid && !busy_dec) begin
    if (byte_i[0] == 1'b0) rx_lo <= rx_data;                        // 偶字节 = 低 8 位
    else lch_flat[byte_i[6:1]*W +: W] <= q88_to_q41({rx_data,rx_lo}); // 奇字节拼高 8 位
    if (byte_i == 7'd75) begin byte_i<=0; start_req<=1; busy_dec<=1; end
```

76 字节 = 38 个 int16 Q8.8，**低位字节在前**；每收齐一个就立刻换算成 Q4.1 写入
`lch_flat` 的对应槽位（`byte_i[6:1]` 就是"字节号 ÷2 = 值序号"）。

### 4.5 start 电平化 —— v4 关键修复之一（:147-152, :216-217）

```verilog
wire dec_ready = (phase == S_IDLE_P) || (phase == S_DONE_P);
wire start     = start_req && dec_ready;
...
if (start_req && !dec_ready) start_req <= 1'b0;   // FSM 离开 ready 态 = 已受理
```

v3 的 start 是单拍脉冲：若恰好落在 ce=0 的拍上，核心根本看不见，帧就丢了。
v4 把 start 改成**电平**：`start_req` 一直举着，直到 FSM 真正离开 ready 态才撤。
这样脉冲再窄也不会被 ce 节拍漏掉——这是"慢时钟域采快脉冲"的标准解法。

### 4.6 回包（:219-242）

`result_valid` 上升沿触发，按 `tx_i` 依次发 8 字节：
`A5 | syndrome_weight | hard_bits[31:0] | {00,hard[37:32]} | 5A`。
发完 `busy_dec<=0`，允许下一帧进来。

### 4.7 LED（:246-249，低有效）

LED1=result_valid（done）、LED2=done 且 syndrome==0（校验全过）、LED3=busy、LED4=uart-rx。

---

## 5. `ldpc_fpga_top.v` —— 纯连线容器（69 行）

唯一职责：实例化 `u_dec` 和 `u_mvm`，接通 5 根握手线
（`request_valid / stage_a5 / mvm_input[133×6] / mvm_valid / mvm_data[95×6]`）。
存在意义 = 让 decoder 和 mvm 能各自单独做 unit test（tb 直接驱动这个接口）。
代价见 §7.4 的 798 FF。

---

## 6. `ldpc_decoder.v` —— FSM 与迭代状态（185 行）

### 6.1 三份存储（:47-51）

```verilog
reg signed [W-1:0] lch [0:37];    // 信道 LLR，帧头载入
reg signed [W-1:0] beta [0:94];   // ★ 唯一的迭代状态，95×6 FF
reg signed [W-1:0] post [0:37];   // 后验，每轮 A5 后刷新
```

**β 是全设计唯一跨拍存活的工作数据**；α 从不寄存。

### 6.2 mvm 输入的拼接（:77-86）

```verilog
if (DEPLOYED != 0) mvm_input[i*W +: W] = beta[i] >>> 1;  // 0.5 边权 = 算术右移
for (i = 0; i < 38; i = i + 1) mvm_input[(95+i)*W +: W] = lch[i];
```

布局：`x[0:94]` = β（除以 2 当 0.5 权重），`x[95:132]` = lch。
`DEPLOYED=0` 是 MATLAB 基线模式（不做 0.5 缩放），用于 tb 对照。

### 6.3 迭代主循环（:123-162）

```verilog
S_WAIT_A2: if (mvm_valid) begin
    beta[i] <= ldpc_sat_mul2(ldpc_clip_msg(beta_raw[i] >>> 1));
    phase <= S_ISSUE_A5;
end
S_WAIT_A5: if (mvm_valid) begin
    post[i] <= ...;  hard_bits[i] <= (值 < 0);
    if (it_q < max_it) { it_q <= it_q+1; phase <= S_ISSUE_A2; }
    else phase <= S_DONE;
end
```

β 回写链：minsum 输出 β_raw → `>>>1`（撤销 0.5）→ clip → ×2（sat_mul2）→ 饱和回 6 bit。
两个饱和函数串联是因为先 6-bit 截回可能撞界，再 ×2 也可能撞界。
`hard_bits` 直接取后验符号位；`information_bits = hard_bits[24:0]`（:43）——
前 25 位是 u，后 13 位是楼梯校验位。

### 6.4 S_DONE 直通重启（:164-178）

```verilog
S_DONE: begin
    result_valid <= 1'b1;
    if (start) begin  /* 直接装载下一帧，进 S_ISSUE_A2 */ end
end
```

v3 这里 `start` 只用于回 S_IDLE，下一帧必须再等一个脉冲——**每两帧丢一帧**。
v4 让 S_DONE 直接接受 start（配合 board_top 的电平化 start）彻底修复。
头注释里写了完整因果链。

---

## 7. `ldpc_mvm.v` —— A2/A5 两级稀疏 MVM（328 行）

### 7.1 输入复制寄存器（:22, :39-53）

```verilog
reg signed [W-1:0] x [0:132];          // 133×6 = 798 FF
if (request_valid) for (i=0;i<133;i=i+1) x[i] <= mvm_input[i*W +: W];
```

模块边界税：mvm 是独立模块，必须把输入先打一拍，于是 decoder 里已有的
beta+lch（798 bit）在这里被**完整复制了一份**——占全片 FF 的 ~44%。
省掉的办法是把 mvm 内联进 decoder，代价是失去独立 unit test。**这是现成的 v5 优化点。**

### 7.2 A2 级：逐边、除自己（:57-247，`stage_q=0` 分支）

```verilog
acc = x[1] + x[2] + x[95];  mvm_data[0] = sat_clip(acc);  // α0 = β1+β2+lch0
acc = x[0] + x[2] + x[95];  mvm_data[1] = sat_clip(acc);  // α1 = β0+β2+lch0
acc = x[0] + x[1] + x[95];  mvm_data[2] = sat_clip(acc);  // α2 = β0+β1+lch0
...
acc = x[61] + x[115];       mvm_data[60] = sat_clip(acc); // u20 度2：α = β+ lch
acc = x[132];               mvm_data[94] = sat_clip(acc); // p12 度1：直通，0 个加法器
```

95 行展开式就是**边表的变量视角**：
- 边 0–59（u0–u19，列重 3）：每条 2 个加法 → 120 个
- 边 60–93（u20–u24、p0–p11，列重 2）：每条 1 个 → 34 个
- 边 94（p12，列重 1）：直通 → 0 个

**A2 共 154 个加法器**。"除自己"= 同一个变量位的几条边互相做排除项。

### 7.3 A5 级：逐位、不除自己（:248-325，`stage_q=1` 分支）

```verilog
acc = x[0]+x[1]+x[2]+x[95];  mvm_data[0] = sat_clip(acc);  // post0 = α0+α1+α2+lch0
acc = x[94]+x[132];          mvm_data[37] = sat_clip(acc); // p12：1 个加法
```

38 行，按列重展开：20×3 + 17×2 + 1×1 = **95 个加法器**。两级合计 **249 个**。
每个加法器输出都过 `sat_clip`（W_ACC=8 算完钳回 6 bit）。

### 7.4 为什么叫 MVM

数学上这就是 y = A·x 的稀疏矩阵乘（A 是 0/1 关联矩阵）：A2 是 95×133 的
"边×(消息+信道)"矩阵，A5 是 38×133 的"位×边"矩阵。
头注释 `Connectivity is wired adders, not RRAM` 点明：同一张 0/1 图，
FPGA 上是接线加法器，忆阻器 crossbar 板上是物理点导通/断开——
两者是同一个稀疏 MVM 的两种物理实现。

---

## 8. `ldpc_minsum.v` —— 校验侧 Min-Sum（91 行，纯组合）

### 8.1 打包/解包（:18-24）

```verilog
generate for (gi = 0; gi < 95; gi = gi + 1) begin : g_unpack
    assign alpha[gi] = alpha_flat[gi*W +: W];
    assign beta_flat[gi*W +: W] = beta[gi];
end endgenerate
```

扁平向量 ↔ 数组的纯连线转换，不耗逻辑。

### 8.2 min1/min2 扫描（:52-73）

```verilog
for (k = 0; k < 8; k = k + 1) if (k < deg) begin
    aval = alpha[ldpc_chk_edge(c[3:0], k[2:0])];   // ← 边表唯一被"用"的地方
    total_sign = total_sign ^ sgn;                  // 全行符号积（异或树）
    if (abs_v < min_v) { second_v <= min_v; min_v = abs_v; min_pos = k; }
    else if (abs_v < second_v) second_v = abs_v;
end
```

每行只记三样：**最小值、次小值、最小值的位置**。
这就是 OMS（offset-free min-sum）的核心——后面每条边的输出幅值取
"最小值，除非自己就是最小值，那就取次小值"（:80），
从而避免"自己减自己 = 0"的信息塌缩。度 6/7/8 → 比较树深 2~3 级，13 行并行。

### 8.3 except-self 符号（:75-87）

```verilog
if (total_sign ^ sgn) beta[e] = -selected;   // 排除自己的符号 = 全行 XOR 自己
else beta[e] = selected;
```

除符号外不需要重新累加——一次 XOR 就得到"除自己外的符号积"。

### 8.4 两个细节

- **零 LLR 当正数**（:62 注释）：`sgn = aval[W-1]`，+0 的符号位是 0，
  与 MATLAB `sign()` 的 fixup 行为一致，保证逐位等价。
- **sat_abs(:36-46)**：对 −32 单独处理（`-(-32)` 会溢出 6 bit），钳到 +31。

---

## 9. `ldpc_syndrome.v` —— 校验方程（45 行）

```verilog
syndrome_bits[0] = ^(hard_bits & ldpc_h_row(4'd0));   // 13 条常数索引赋值
syndrome_weight = (+13 项 12-bit 零扩展求和);
```

**v3.1 修复史**（头注释）：原来是 `for (c=0;c<13;c=c+1) syndrome_bits[c] = parity;`
——整数变量 c 做位选 LHS，XSim 2018.3 行为仿真出错位选，
症状是 syndrome_bits 变成 bit0 奇偶值复制 13 份（0 或 8191），
而 syndrome_weight 一直正确。改成 13 条显式赋值后仿真/综合等价。
教训：**2018.3 的 XSim 对变量位选 LHS 不可靠，写 RTL 时直接展开**。

---

## 10. `ldpc_uart_rx.v` / `ldpc_uart_tx.v`（82 / 49 行）

### RX（4 状态）

```
状态0 空闲：rx_sync[1]==0（起始位）→ 状态1
状态1 半位验证：等 HALF=217 拍再查一次，仍是 0 才认（滤毛刺）→ 状态2
状态2 收 8 位：每 CPB=434 拍右移一位 {rxd, shift[7:1]}
状态3 停止位：等满 CPB → data<=shift, valid<=1
```

- `rx_sync` 两级同步（:23-28）防亚稳态；半位二次验证是 UART 解码的标准抗抖。
- 434 = 50e6/115200（误差 +0.03%，一帧 10 位累计不到半个位，安全）。

### TX

10 位移位寄存器预装 `{1'b1, data, 1'b0}`（停止位+数据+起始位），
每个 CPB 拍移出一位，移完 10 位回空闲。`busy` 供上层避免重入。

---

## 11. 硬件账与遗留优化点

| 项目 | 数值 | 出处 |
|---|---|---|
| LUT / FF | ≈5340（26%）/ ≈1830 | results_v4 综合报告 |
| BRAM / LUTRAM / DSP | 0 / 0 / 0 | 边表编译期折叠的实证 |
| 加法器 | 249（A2 154 + A5 95） | 逐行数 ldpc_mvm.v |
| 关键路径 | 26.25 ns @ 50M 探针 | A2 加法树→Min-Sum 树（α 不寄存） |
| Fmax | ≥36 MHz 实锤，上界 ≈37.9 | clk36 收敛 WNS +0.537 ns |

**现成优化点（v5 候选）**
1. **省 798 FF**：mvm 内联进 decoder（或让 mvm 直读 beta/lch），省 ~44% FF；
2. **α 打一拍寄存器**：把 A2/Min-Sum 拆到两拍，Fmax 可再抬，
   代价是每轮多 1 拍、时序收敛工作量大——与"要不要做 layered"同属架构级决策，暂缓；
3. syndrome 的 13 项求和可换 popcount 树，但只有 4 bit 输出，收益可忽略。
