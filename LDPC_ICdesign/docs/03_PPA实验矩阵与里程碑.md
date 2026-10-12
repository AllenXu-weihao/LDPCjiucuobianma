# PPA 实验矩阵与里程碑

## 1. 先补齐的设计输入

| 输入 | 必填内容 |
|---|---|
| 工艺 | 节点、foundry/PDK 版本、标准单元库版本 |
| PVT | 电压、温度、RC corner、OCV/AOCV/POCV 方法 |
| 目标 | 频率、最大面积、峰值/平均功耗、占空比 |
| 集成 | SoC IP 或独立芯片；总线、SRAM、pad、时钟/复位来源 |
| 测试 | scan 数量、压缩、ATPG 覆盖率、JTAG、MBIST |
| 工作负载 | 典型 SNR、平均迭代、帧间空闲、最坏向量 |

没有这些输入时只做“可综合性和相对结构实验”，不发布流片级 PPA。

## 2. 实验矩阵

建议频率扫描从 50/100/150/200 MHz 起步，再根据首轮 WNS 收缩区间。

| ID | RTL | 频率扫描 | 功耗向量 | 目的 |
|---|---|---|---|---|
| A0 | v4 等价核，ce=1 | 50~200 MHz | 固定 6 轮 | 真实 ASIC 基线 |
| A1 | MVM/Min-Sum 边界打拍 | 100~400 MHz | 同 A0 | 判断流水是否净增吞吐/能效 |
| A2 | 平衡 min1/min2 树 | 同 A1 | 同 A0 | 比较逻辑深度与面积 |
| A3 | MVM 快照优化 | 以 A1 最佳点为中心 | 同 A0 | 评估 798-bit FF 成本 |
| A4 | A1 + 早停 | 固定频率 | SNR 1~6 dB | 平均能量/尾时延 |
| A5 | A1 + ICG | 固定频率 | 10/50/100% 占空比 | 空闲功耗与 clock tree |
| A6 | W=5 | 固定频率 | BER/FER 全套 | 面积收益是否值得量程风险 |

每个实验必须输出：cell area、sequential/combinational 占比、WNS/TNS、最大频率、动态/漏电、能量/帧、吞吐、拥塞/布线长度、回归状态。

## 3. 评价公式

```text
latency_s = cycles / fclk_hz
information_throughput = K * fclk_hz / initiation_interval_cycles
energy_per_frame = active_power * active_time
energy_per_information_bit = energy_per_frame / K
```

固定 6 轮 A0 的 `cycles=37`。有背压时区分核 latency 与系统 initiation interval；有早停时同时报告均值和 P95/P99。

## 4. 里程碑

### M0：基线冻结（本包）

- v4 源码哈希、功能证据、周期勘误、ASIC 边界、初始 SDC 和综合模板。

### M1：标准单元首轮综合

- A0 在目标库展开成功；lint/回归 PASS；50~200 MHz sweep；首份面积/时序报告。

### M2：架构选择

- A1/A2 与 A0 逐位等价；用“吞吐、面积、能量/帧”选主架构，而非只选最高频率。

### M3：低功耗与 DFT

- 早停、ICG、scan 插入；门级活动反标；ATPG 与 RDC/CDC 关闭。

### M4：物理预研

- floorplan、拥塞、CTS、post-route STA/power；确认固定图布线是否成为新瓶颈。

### M5：流片评审

- 规格冻结、PVT/模式覆盖、签核清单、测试与封装方案完整后才进入 tapeout。

## 5. Go/No-Go 建议

- Go：A0 全回归通过且至少一个目标频率在最差角收敛；A1 的吞吐或能量有明确净收益；接口/DFT/电源方案确定。
- No-Go：仍以 FPGA LUT/功耗外推 ASIC；使用错误的 0.134 us 时延；靠未验证 multicycle 掩盖路径；未定义工艺和 PVT 就承诺 PPA。

