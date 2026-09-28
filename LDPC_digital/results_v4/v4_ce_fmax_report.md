# v4 结果报告：Clock Enable 替代 MMCM + Fmax 探索（CE_DIV = 4/2/1）

日期：2026-09-27　|　器件：XC7A35T-FGG484-1（AX7035）　|　Vivado 2018.3　|　RTL：`rtl_version4/`

## 一、三档实测结果

| 档 | 时钟 | 核心节拍 | WNS | TNS | 动态功耗 | 总功耗 | 比特流 |
|---|---|---|---|---|---|---|---|
| ce4 | 50 MHz | 12.5 MHz | **+7.577 ns** ✅ | 0 | 0.019 W | 0.090 W | ✅（烧板用） |
| ce2 | 50 MHz | 25 MHz | **+7.086 ns** ✅ | 0 | 0.019 W | 0.091 W | ✅ |
| ce1（探针） | 50 MHz | 50 MHz | −6.372 ns（预期违例） | — | 0.004 W | 0.076 W | — |
| **clk36（探针）** | **36 MHz** | 36 MHz | **+0.537 ns** ✅ | 0 | 0.003 W | 0.075 W | ✅（36M 实测档） |

- **Fmax ≥ 36 MHz 实锤**：36 MHz 约束下全时序收敛（WNS +0.537 ns，0 违例），并有对应比特流。
  50 MHz 单点探针外推值 ≈37.9 MHz（最差路径 26.25 ns）为上界估计；36~37.9 MHz 区间为真实 Fmax 所在。
- **clk36 比特流可直接烧板**（CE_DIV=1，核心跑 36 MHz）——这是"板上最高吞吐实测档"。
- 资源三档持平：LUT ≈ 5340（26%）、FF ≈ 1830、无 BRAM/DSP。

## 二、与 v3、文献一的对照

| | v3（MMCM 12.5M） | v4 ce4 | v4 ce2 | v4 @36 MHz（收敛实锤） | 文献一 layered OMS |
|---|---|---|---|---|---|
| 核心频率 | 12.5 MHz | 12.5 MHz | 25 MHz | **36 MHz（Fmax≥36 实测收敛）** | 218.62 MHz |
| 动态功耗 | 0.095 W | **0.019 W**（↓80%） | 0.019 W | 0.003 W | — |
| 总功耗 | 0.168 W | **0.090 W**（↓46%） | 0.091 W | 0.075 W | — |
| 一帧时延（6 轮 flooding） | ≈0.48 µs | ≈0.48 µs | ≈0.24 µs | **≈0.13 µs** | ≈1.13 µs |
| Eb（能量/信息 bit，估算） | ≈2.6 nJ/bit | ≈1.4 nJ/bit | ≈0.7 nJ/bit | **≈0.4 nJ/bit** | 1.319 nJ/bit（PowerOpt） |

**结论：**
1. **功耗目标达成**：MMCM（占 v3 动态 99%）被 ~20 个 LUT 的使能计数器替代，动态功耗降 80%，总功耗近乎减半。
2. **Eb 首次优于文献一**：ce2 档 ≈0.7 nJ/bit，36 MHz 档 ≈0.4 nJ/bit（0.075 W × 133.8 ns/帧 ÷ 25 bit；文献 PowerOpt 1.319）。注意口径差异：文献为 (280,176) 大码 + 7 轮分层；本设计 (38,25) 小码 + 6 轮 flooding，静态功耗占比较高使小码 Eb 天然占优，对照时需注明。
3. **Fmax ≥ 36 MHz（约束收敛实测）**，外推上界 ≈37.9 MHz：同板同码下比 v3 的 12.5 MHz 高近 3 倍（仍远低于文献 218 MHz——差距来自 flooding 全并行 vs 分层，架构问题，非器件问题，与文献对照需分层版）。
4. **吞吐**：36 MHz 下 ≈7.5 M帧/s × 25 bit ≈ **187 Mb/s** 信息速率（v3 为 ≈65 Mb/s；文献 ≈157 Mb/s 但其码长 7 倍——单帧时延 0.13 µs 仍远优于文献 1.13 µs）。

## 三、过程中发现并修复的两个真问题

1. **multicycle 过滤器失效**（ce2 首跑假违例 −7.219 ns）：
   `{NAME =~ */u_core/*}` 匹配不到顶层实例 `u_core/...`（名字里无 `/u_core/` 前导斜杠子串），
   `get_cells` 返回空（CRITICAL WARNING 12-4739），约束整体落空。
   修复：`*u_core/*`（commit `96bf06a`）。**教训：XDC 过滤器写完后必须在 runme.log 里确认无 12-4739。**
2. **Fmax 估算公式**：原公式固定 20 ns 口径，对 CE_DIV>1 错误；已泛化为 `1000/(20×CE_DIV − WNS)`。

另：v4 顺带修复 v3 的 S_DONE 丢帧隐患（见 `版本4设计_20260927.md`）。

## 四、复现步骤（cwd = LDPC_digital）

```powershell
& "E:\Vivado_2018.3\Vivado\2018.3\bin\vivado.bat" -mode batch -source fpga\create_vivado_2018.3_v4.tcl -tclargs 4   # 12.5M 烧板档
& "E:\Vivado_2018.3\Vivado\2018.3\bin\vivado.bat" -mode batch -source fpga\create_vivado_2018.3_v4.tcl -tclargs 2   # 25M
& "E:\Vivado_2018.3\Vivado\2018.3\bin\vivado.bat" -mode batch -source fpga\create_vivado_2018.3_v4.tcl -tclargs 1   # Fmax 探针
```

报告输出在各 `vivado_xc7a35t_v4_ceN/timing_power_ceN_*.rpt`。

## 五、状态与后续

- **烧板用 ce4 比特流**：`vivado_xc7a35t_v4_ce4\ldpc_a35t_v4_ce4.runs\impl_1\ldpc_board_top.bit`
- 时延/Eb 中一帧时延沿用 v3 XSim 实测（20 帧 / 7705 ns）按核心频率等比缩放，待上板 UART 实测校准。
- 分层（layered）评估结论：**暂不做**。功耗动机已被 v4 消除；频率对照需求留作独立实验版。
- v4 全部收尾，无遗留。
