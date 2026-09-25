# LDPC 纯 FPGA 部署报告（已综合、已出比特流）

日期：2026-09-20（实现完成）  
工具：Vivado **2018.3**（`E:\Vivado_2018.3\Vivado\2018.3`）  
金标：MATLAB `LDPC_matlab/LDPC`（`y = x * A` + Min-Sum），**不接忆阻器**。

本报告只记录已经跑完的综合 / 布局布线 / 比特流。板上 JTAG 实测未写入本文件。

---

## 1. 结论

| 项 | 结果 |
|----|------|
| 工程 | 已建立并编译通过 |
| 比特流 | 已生成 |
| 时序 | **约束全部满足**（`All user specified timing constraints are met.`） |
| 50 MHz 直接跑 Min-Sum | **不满足**；核改为 **12.5 MHz** |
| 换更快/更大的板 | **不能**把 ~47 ns 组合路径压到 20 ns |
| 忆阻器 | 本比特流不使用 |

工程：`LDPC_digital/vivado_xc7a35t/ldpc_a35t.xpr`  
比特流：`LDPC_digital/vivado_xc7a35t/ldpc_a35t.runs/impl_1/ldpc_board_top.bit`

---

## 2. 器件与板级

| 项 | 选型 / 实测工程 |
|----|-----------------|
| 器件 | **XC7A35T-1FGG484C**（Vivado：`xc7a35tfgg484-1`） |
| 系列 | Artix-7，速度档 **-1** |
| 参考板 | ALINX / 黑金 **AX7035**（实物若为 `-2` 工业档，封装相同，一般可直接下载） |
| 板级顶层 | `rtl/ldpc_board_top.v` |
| 算法核 | `rtl/ldpc_fpga_top.v`（FSM + 片上稀疏 A2/A5 + Min-Sum） |

引脚（AX7035 手册）：

| 信号 | 管脚 | 说明 |
|------|------|------|
| `clk_50m` | Y18 | 50 MHz 有源晶振 |
| `rst_n` | F20 | RESET，低有效 |
| `key1_n` | M13 | KEY1，低有效；按下启动 LLR=2.0 演示 |
| `uart_rxd` | G15 | FPGA 收（CP2102） |
| `uart_txd` | G16 | FPGA 发 |
| `led_n[0..3]` | F19, E21, D20, C20 | 低电平点亮 |

占用 **9** 个 Bonded IOB。38×16 的 LLR 不拉到封装，只在片内宽总线。

---

## 3. 算法在 FPGA 上怎么落

MATLAB 默认 `deployed`、迭代 6、Q8.8、clip=50、边权 0.5。

```text
38 个信道 LLR
    → 片上 A2 稀疏加（133→95）     ldpc_mvm  stage=0
    → 数字 Min-Sum                  ldpc_minsum
    → 片上 A5 稀疏加（133→38）     ldpc_mvm  stage=1
    → 硬判决 + H 模2 综合           ldpc_syndrome
    → 未满 6 轮则回到 A2
```

边权 0.5：`DEPLOYED=1` 时前 95 路输入算术右移，A2/A5 用全 1 连接做加法，与 MATLAB `x * A_multivalue` 结合律等价。

板级激励：

- **KEY1**：38 个 LLR 全写成 `512`（2.0），对应 MATLAB `Lch=2*ones(1,38)`。
- **UART 115200 8N1**：主机发 76 字节（38 个 int16 小端 Q8.8）；回 `0xA5 + syndrome + 5 字节 hard_bits + 0x5A`。
- LED1 = `result_valid`；LED2 = 综合为 0；LED3 = 忙；LED4 = 正在收串口。

---

截图位说明（资源、时序、时间、功耗、波形）：[LDPC_FPGA实现.md](LDPC_FPGA实现.md)

同一页对照：[FPGA实现总览.html](FPGA实现总览.html)

## 4. Vivado 跑完的数据

实现报告日期：2026-09-20 23:48（本机 `DESKTOP-D2C814G`）。

### 4.1 资源（布局后）

器件报表可用 LUT 为 20800（Artix-7 35T 的 LUT6 计数；逻辑单元规格书常写 33280）。

| 资源 | 使用 | 可用 | 占用 |
|------|------|------|------|
| Slice LUT | 16512 | 20800 | **79.38%** |
| Slice Register | 4909 | 41600 | 11.80% |
| Slice | 4471 | 8150 | 54.86% |
| CARRY4 | 2134 | 8150 | 26.18% |
| BRAM | 0 | 50 | 0 |
| DSP | 0 | 90 | 0 |
| IOB | 9 | 250 | 3.60% |

LUT 偏高，主要来自 **组合 Min-Sum + 稀疏加法树**，不是存储。35T 仍放得下，再往上塞别的逻辑会挤。

### 4.2 时钟与时序（布线后摘要）

| 时钟 | 周期 | 频率 | 最差建立 WNS | 最差保持 WHS |
|------|------|------|----------------|----------------|
| `sys_clk`（晶振） | 20 ns | 50 MHz | +18.429 ns | +0.417 ns |
| `clk_12m5`（核） | 80 ns | **12.5 MHz** | **+33.194 ns** | +0.022 ns |

设计总体：WNS **+18.429 ns**，TNS 0，建立/保持失败端点 **0**。

核时钟关键路径：

- 起点：`u_core/u_mvm/x_reg[...]`
- 终点：`u_core/u_dec/beta_reg[...]`
- 数据延迟约 **46.9 ns**（逻辑 ~13 ns，**布线 ~34 ns，约 72%**）
- 逻辑级数 **46**（CARRY4 + LUT）

含义：A2 组合加完后，同一拍还要穿过整个 Min-Sum 才写 `beta`。

### 4.3 功耗（工具估计，典型工艺）

向量无关估计约 **0.074 W**（动态 0.002 W，静态 0.072 W），当时没有 SAIF，置信度 Medium。

2026-09-22 已用布线后功能网表做门级仿真，把 `sim/ldpc_decode.saif` 回注。匹配 **33573/33573（100%）**，置信度 **High**。译码窗口 3.120 µs 内片上功耗 **0.090 W**（动态 0.019 W，静态仍 0.072 W）。该窗口能量约 **281 nJ**。报表：`sim/ldpc_board_top_power_saif.rpt`。

### 4.4 第一次 50 MHz 直跑（已放弃）

曾把译码器直接挂在 50 MHz 上：

- 周期 20 ns，路径约 38 ns 量级，WNS 约 **−18 ns**
- 布线后路径仍约 47 ns，50 MHz 差一倍以上
- 比特流虽能写出，但 **时序不闭合，不能当功能结果**

当前比特流已改为 50 MHz 四分频 → 12.5 MHz，UART 波特率分频按 12.5 MHz、`CLKS_PER_BIT=108`（115200）。

---

## 5. 为什么不换板

要在 50 MHz（20 ns）走完 ~47 ns 的组合云，需要把延迟砍掉一半以上。

| 更换 | 预期 |
|------|------|
| 同封装改 **-2** | 组合大约再快约 10%，仍远大于 20 ns |
| Artix-7 **100T** | LUT 更多，本核瓶颈是路径长度，布线可能更长 |
| Kintex / UltraScale | 工艺更快，仍很难把 46 级云压进 20 ns |

有效办法在 **同一颗 35T** 上：给 MVM 输出和 Min-Sum 打拍，或状态机多等 2～3 拍（50 MHz × 3 = 60 ns > 47 ns）。12.5 MHz、6 轮迭代总时间仍是微秒级，对这颗短码够用。

---

## 6. 文件对照

| 文件 | 角色 |
|------|------|
| `rtl/ldpc_board_top.v` | 板级：分频、UART、KEY、LED |
| `rtl/ldpc_fpga_top.v` | 纯数字译码顶层 |
| `rtl/ldpc_decoder.v` | MATLAB `ldpc_fpga_step` |
| `rtl/ldpc_mvm.v` | MATLAB `y=x*A` 稀疏加 |
| `rtl/ldpc_minsum.v` | MATLAB Min-Sum |
| `rtl/ldpc_syndrome.v` | `H*bits mod 2` |
| `fpga/ax7035.xdc` | 管脚与时钟 |
| `fpga/create_vivado_2018.3.tcl` | 建工程 / 可选全编译 |
| `fpga/run_vivado.bat` | 调用本机 2018.3 |

重编：

```bat
cd LDPC_digital
set RUN_IMPL=1
fpga\run_vivado.bat
```

打开 GUI：

```bat
call E:\Vivado_2018.3\Vivado\2018.3\settings64.bat
vivado LDPC_digital\vivado_xc7a35t\ldpc_a35t.xpr
```

---

## 7. 上板检查清单（尚未记入实测）

1. JTAG 下载 `ldpc_board_top.bit`。  
2. 按 KEY1：期望 LED1、LED2 亮（全零码、正 LLR、综合 0）。  
3. 串口 115200：76 字节 LLR，回包以 `A5` 开头、`5A` 结尾。  
4. 若板子丝印为 XC7A35T-**2**FGG484I，下载失败再把 part 改为 `xc7a35tfgg484-2` 重出 bit。

详细引脚与操作见 `fpga/README.md`。MATLAB 原文仍以 `LDPC_matlab/LDPC_MATLAB母源导读.md` 为准。
