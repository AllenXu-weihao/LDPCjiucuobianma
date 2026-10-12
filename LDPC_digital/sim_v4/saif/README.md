# 版本 4 · SAIF 回注（真实翻转率反标功耗）

> 目的：把「矢量无关估算」的功耗数字换成**有真实活动率背书**的数字。
> 这是 v4 功耗结论能否对外引用的唯一钥匙。
>
> 一键跑：`sim_v4\saif\run_saif_v4_all.bat`（默认 ce4 档，约 3~8 分钟）

---

## 0. 为什么必须做这一步（先看这组事实）

同一份 **v1 设计**（`vivado_xc7a35t` 工程，LUT 16512 / FF 4909 / CARRY4 2134），
同一个 `report_power`，只差一步 SAIF 反标：

| | 无 SAIF（矢量无关估算） | 有 SAIF（反标） | 差异 |
|---|---|---|---|
| 动态功耗 | **0.002 W** | **0.019 W** | **9.5×** |
| Slice Logic | `<0.001 W` | `0.008 W` | — |
| Signals | `<0.001 W` | `0.008 W` | — |
| 置信度 | Medium | **High** | — |
| 网表匹配 | NA | **100% (33573/33573)** | — |

**结论：Vivado 的矢量无关估算对这类"稀疏活动"设计会严重低估动态功耗（差一个数量级）。**
数字在没反标之前只配当趋势看，不能写进文档对外的结论。

（报告原件：`sim/ldpc_board_top_power_saif.rpt` = 有 SAIF；`vivado_xc7a35t/ldpc_a35t.runs/impl_1/ldpc_board_top_power_routed.rpt` = 无 SAIF。）

### 由此需要更正的两个旧说法

1. ❌「v3 动态 0.096 W 中 MMCM 硬宏独占 0.095 W」——那是**无 SAIF** 报的数。
   有 SAIF 时整片 `Clocks` 项（含 MMCM）只有 **0.002 W**。
   **MMCM 在真实活动下几乎不耗电**，所以「用 clock enable 换掉 MMCM 省 80% 功耗」这个叙事
   在 SAIF 口径下**不成立**（省的是 0.002 W 量级）。
2. ❌「v4 ce4 档估出 0.019 W，等于 v1 的真实值，说明估算碰巧对了」——**纯属数字巧合**。
   v4 无 SAIF 的 0.019 W 是 **CE_DIV>1 引入的高扇出 `ce` 使能网（1831 个负载）被套默认翻转率**
   造成的虚高；而 v1 无 SAIF 的 0.002 W 是内部节点被估太低。两个方向都错，只是数值撞上了。

> 上一份 `results_v4/v4_功耗布局布线_与位宽验证_合并报告.md` 里对功耗口径的修正需要按本节重写。

---

## 1. 三步流程

| 步骤 | 做什么 | 工具 | 脚本 |
|---|---|---|---|
| 1 | 从**实现后检查点**导出功能仿真网表 | Vivado batch | `export_funcsim_v4.tcl` |
| 2 | 用该网表跑仿真，录全片翻转率 → `.saif` | xvlog/xelab/xsim | `tb_saif_board_v4.v` + `run_saif_v4.tcl` |
| 3 | 把 `.saif` 反标回同一检查点，出功耗报告 | Vivado batch | `report_power_saif_v4.tcl` |

**步骤 1 为什么不能省**：`read_saif` 按**层次名**匹配。只有从同一个 `routed.dcp`
导出的 `-mode funcsim` 网表，层次名才和实现后设计逐一对得上——v1 时代这样做到 100% 匹配、
置信度 High。直接拿 RTL 仿真的 SAIF 去反标，匹配率会很惨。

### 一键（推荐）

```bat
cd /d C:\Users\123\Desktop\LDPCjiucuobianma\LDPC_digital
sim_v4\saif\run_saif_v4_all.bat          REM 默认 ce4（12.5 MHz，烧板档）
sim_v4\saif\run_saif_v4_all.bat clk36    REM 换 36 MHz 探针档
```

### 分步（手工）

```powershell
Set-Location "C:\Users\123\Desktop\LDPCjiucuobianma\LDPC_digital"
$V = "E:\Vivado_2018.3\Vivado\2018.3\bin"

# 步骤 1
& "$V\vivado.bat" -mode batch -source sim_v4\saif\export_funcsim_v4.tcl -tclargs ce4

# 步骤 2（在 sim_v4\saif\saif_work 里执行）
& "$V\xvlog.bat" -L unisims_ver -L secureip -i sim_v4\saif sim_v4\saif\ldpc_board_top_v4_funcsim.v sim_v4\saif\tb_saif_board_v4.v
& "$V\xvlog.bat" -L secureip "E:\Vivado_2018.3\Vivado\2018.3\data\verilog\src\glbl.v"
& "$V\xelab.bat" -L unisims_ver -L unimacro_ver -L secureip -debug typical work.tb_saif_board_v4 work.glbl -s saif_v4_snap
& "$V\xsim.bat" saif_v4_snap -tclbatch sim_v4\saif\run_saif_v4.tcl

# 步骤 3
& "$V\vivado.bat" -mode batch -source sim_v4\saif\report_power_saif_v4.tcl -tclargs ce4

# 看结果（三方对照）
& "C:\Users\123\AppData\Local\Programs\Python\Python312\python.exe" sim_v4\saif\parse_power_saif_v4.py ce4
```

---

## 2. 文件与产物

| 文件 | 作用 |
|---|---|
| `precheck_saif_v4.py` | 跑前自查（Vivado 工具 / 四档 dcp / 端口 / 目录可写） |
| `export_funcsim_v4.tcl` | 步骤 1：导 funcsim 网表 + **自动探测**消抖计数器层次名 |
| `tb_saif_board_v4.v` | 步骤 2：激励（KEY1 触发单帧解码，与 v1 口径一致） |
| `run_saif_v4.tcl` | 步骤 2：xsim 内录 SAIF 的时序脚本 |
| `report_power_saif_v4.tcl` | 步骤 3：open_checkpoint → read_saif → report_power |
| `run_saif_v4_all.bat` | 三步一键 |
| `parse_power_saif_v4.py` | 解析报告 + 出「v4-SAIF / v4-无SAIF / v1-SAIF」三列对照 |
| `saif_hier_v4.vh` | **自动生成**，勿手改（消抖计数器实际名） |
| `ldpc_board_top_v4_funcsim.v` | **自动生成**（约 8 MB） |
| `ldpc_decode_v4.saif` | **自动生成**（这次的核心产物） |
| `ldpc_board_top_v4_power_saif_<档>.rpt` | **自动生成**（带 SAIF 的功耗报告） |

---

## 3. 与 v1/v2 老流程的四处差异（照抄会踩坑）

| # | 老流程（`sim/tb_saif_board*.v`） | v4 必须改成 | 不改的后果 |
|---|---|---|---|
| 1 | 复位后只等 16 个 clk | **等 300 个 clk** | v4 新增 `por_cnt`，要计满 8'hFF(255) 拍 `rst_all_n` 才拉高。等不够 → 消抖/解码全程复位 → `start` 永远不动 → 仿真白跑 |
| 2 | `force dut.db_cnt_reg = 20'd1000000` | **`23'd4000000`**；名字可能带 `_reg`，脚本自动探测 | 位宽/终值不对 → 消抖不触发 |
| 3 | 时钟双域（MMCM 12.5M + 50M），用 `@(posedge dut.clk)` | **单 50M 域，`@(posedge clk_50m)`** | v4 已移除 MMCM，没有 `dut.clk` 这个内部信号 |
| 4 | ARM 判据用内部信号 `dut.start` | **改用端口 `led_n[2]`（= `~busy_dec`）** | 内部 wire 被综合改名/优化后，xelab 直接报层次名找不到 |

第 4 条值得展开：`busy_dec` 恰好在 `key1_fall` 那一拍拉起，所以 `led_n[2]` 是「解码已接受」
的**端口级**判据——窗口起点对齐精度不输 `dut.start`，但不依赖任何可能被改名的内部路径。

---

## 4. 记录窗口的定义（决定数字能不能横比）

```
复位 300 拍  →  KEY1 按下  →  force 跳过 80 ms 消抖  →  busy 拉起 [SAIF 开录]
             →  解码 6 轮迭代跑完 result_valid=1 [SAIF 关]
```

- 窗口 ≈ **100~120 个 50 MHz 时钟**（ce4 档：25 个 ce 拍 × 4 拍 + 启动）
- 与 v1 的 `tb_saif_board.v` **同构**（同样走真 KEY1 路径、同样 Lch=+2、同样到 result_valid 为止），
  所以本次 v4-SAIF 与 v1-SAIF 的数字**可直接横比**
- 窗口**不含** UART 收包与回包路径。想覆盖的话，用 `-d LONG_WINDOW`（见 §7）
- 横比前先看 `xsim.log` 里打印的窗口起止 `t_ns`，两边窗口长度差太多就不能直接比

---

## 5. 跑前自查

```powershell
& "C:\Users\123\AppData\Local\Programs\Python\Python312\python.exe" sim_v4\saif\precheck_saif_v4.py
```

会逐项确认：Vivado 四个命令行工具、`glbl.v`、六个脚本自身、**四档 `routed.dcp`**、
v4 顶层端口、`por_cnt` 存在、`db_cnt` 位宽 23、产物目录可写。
（首次运行结果：全绿，四档 dcp 都在。）

---

## 6. 预期结果与判读

跑完后 `parse_power_saif_v4.py` 会打出三列。**判读四问**：

1. **网表匹配率** 是否 100%？低于 100% 说明 `read_saif -strip_path` 或 dcp 选错了，先别引用。
2. **置信度** 是否 High？出现 Medium 说明 SAIF 没被吃进去（比如路径写错、文件为空）。
3. **v4-SAIF 的动态功耗落在哪**？
   - 显著低于 0.019 W → 证明 v4 无 SAIF 的估值虚高（`ce` 网被高估），旧结论要改
   - 接近或高于 0.019 W → 说明 LDPC 解码器的真实活动率确实高，ce 分频没白做
4. **和 v1-SAIF（0.019 W / LUT 16512）比**：v4 的 LUT 只有 1/3，若动态功耗也降到
   1/3 左右，那 v4 的省电主要来自**面积缩小**，而不是"移掉 MMCM"。

> ⚠ 无论结果如何，**v4 无 SAIF 的 0.019 W 与 v1 有 SAIF 的 0.019 W 数值相同纯属巧合**，
> 不要用"两者相等"去论证"估算很准"。

---

## 7. 可选开关

| 开关 | 加在哪 | 作用 |
|---|---|---|
| `-d LONG_WINDOW` | xelab 命令 | SAIF 窗口延长 36000 clk，覆盖 8 字节 UART 回包（约 +34720 clk），活动率更贴近真实使用 |
| 档位参数 `ce2/ce1/clk36` | 步骤 1 与步骤 3 | 换档做对比。**建议 ce4（烧板档）+ clk36（CE_DIV=1、无 `ce` 网，估算最干净）各做一次**，两者对比直接回答"CE 分频到底省不省电" |

`clk36` 档特别值得做：它 `CE_DIV=1`，没有高扇出 `ce` 使能网，是判断
「无 SAIF 估算为什么会虚高」的最佳反证。

---

## 8. 故障排查

| 现象 | 原因 | 处理 |
|---|---|---|
| `FAIL busy never asserted` | force 目标名不对，或 POR 没等够 | 看 `export_funcsim_v4.tcl` 打印的 `DB_CNT_SIG`；确认是 `db_cnt_reg` 而非 `db_cnt`；确认 TB 里是 300 拍 |
| xelab 报 `Unable to find instance tb_saif_board_v4/dut/db_cnt*` | 网表把消抖计数器优化了 | 会看到 export 脚本打出的 `!! 警告`。改用 `-d LONG_WINDOW` 或走 UART 激励 |
| `Design Nets Matched` 很低 | `read_saif -strip_path` 的路径写错，或步骤 1 与步骤 3 用了不同档 | 确认 strip_path = `{tb_saif_board_v4/dut}`，且两次档位参数一致 |
| 步骤 3 报找不到 `.saif` | 步骤 2 没跑成功 | 看 `sim_v4\saif\saif_work\xsim.log` |
| 跑得很慢 | funcsim 网表 8 MB，xvlog 编译 + 仿真耗时 | 正常，3~8 分钟。`xsim` 那步能看到进度 |
| 报告里 `Simulation Activity File` 是 `---` | SAIF 没被读进去 | 报告被覆盖了：确认是 `..._power_saif_<档>.rpt` 而不是工程里那份 |

---

## 9. 与位宽验证的关系

位宽管理（Q4.1 / 饱和 / guard bits）的四个证明是**功能**层面的（`results_v4/v4位宽验证_复现手册.md`）；
SAIF 回注是**功耗**层面的。两者互补：

- 位宽验证证明：改位宽不影响校验功能（代价 0.093 dB）
- SAIF 回注回答：真实活动率下功耗到底多少，`W=5` 之类的面积优化值不值得做

`W=5` 若真能省 LUT，功耗收益必须靠 SAIF 口径衡量——无 SAIF 的估算差异太小，测不出来。

---

生成于 2026-09-28 · 配套：`results_v4/v4_功耗布局布线_与位宽验证_合并报告.md`（功耗口径一节需按本文 §0 修订）
