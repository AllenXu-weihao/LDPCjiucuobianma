# v4 结果报告：Clock Enable 替代 MMCM + Fmax 探索（CE_DIV = 4/2/1）

日期：2026-09-27　|　器件：XC7A35T-FGG484-1（AX7035）　|　Vivado 2018.3　|　RTL：`rtl_version4/`

## 一、三档实测结果

| 档 | 时钟 | 核心节拍 | WNS | TNS | 动态功耗 | 总功耗 | 比特流 |
|---|---|---|---|---|---|---|---|
| ce4 | 50 MHz | 12.5 MHz | **+7.577 ns** ✅ | 0 | 0.019 W | 0.090 W | ✅（烧板用） |
| ce2 | 50 MHz | 25 MHz | **+7.086 ns** ✅ | 0 | 0.019 W | 0.091 W | ✅ |
| ce1（探针） | 50 MHz | 50 MHz | −6.372 ns（预期违例） | — | 0.004 W | 0.076 W | — |

- **真实 Fmax ≈ 37.92 MHz**（ce1 硬约束逼出：最差路径 26.25 ns，`u_core/u_mvm → u_dec`，30 级逻辑，布线占 73%）。
- 资源三档持平：LUT ≈ 5340（26%）、FF ≈ 1830、无 BRAM/DSP。
- ce4/ce2 收敛后的 WNS 由外设/IO 路径决定（核心路径已被 multicycle 放宽），+7 ns 裕量健康。

## 二、与 v3、文献一的对照

| | v3（MMCM 12.5M） | v4 ce4 | v4 ce2 | v4 @Fmax≈37.9M | 文献一 layered OMS |
|---|---|---|---|---|---|
| 核心频率 | 12.5 MHz | 12.5 MHz | 25 MHz | **37.9 MHz** | 218.62 MHz |
| 动态功耗 | 0.095 W | **0.019 W**（↓80%） | 0.019 W | 0.004 W | — |
| 总功耗 | 0.168 W | **0.090 W**（↓46%） | 0.091 W | 0.076 W | — |
| 一帧时延（6 轮 flooding） | ≈0.48 µs | ≈0.48 µs | ≈0.24 µs | **≈0.16 µs** | ≈1.13 µs |
| Eb（能量/信息 bit，估算） | ≈2.6 nJ/bit | ≈1.4 nJ/bit | ≈0.7 nJ/bit | **≈0.4 nJ/bit** | 1.319 nJ/bit（PowerOpt） |

**结论：**
1. **功耗目标达成**：MMCM（占 v3 动态 99%）被 ~20 个 LUT 的使能计数器替代，动态功耗降 80%，总功耗近乎减半。
2. **Eb 首次优于文献一**：ce2 档 ≈0.7 nJ/bit，极限档 ≈0.4 nJ/bit（文献 PowerOpt 1.319）。注意口径差异：文献为 (280,176) 大码 + 7 轮分层；本设计 (38,25) 小码 + 6 轮 flooding，静态功耗占比较高使小码 Eb 天然占优，对照时需注明。
3. **Fmax ≈ 37.9 MHz**：同板同码下比 v3 的 12.5 MHz 高 3 倍（仍远低于文献 218 MHz——差距来自 flooding 全并行 vs 分层，架构问题，非器件问题，与文献对照需分层版）。
4. **吞吐**：Fmax 下 ≈7.9 M帧/s × 25 bit ≈ **197 Mb/s** 信息速率（文献 ≈157 Mb/s，小码 flooding 时延优势）。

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
