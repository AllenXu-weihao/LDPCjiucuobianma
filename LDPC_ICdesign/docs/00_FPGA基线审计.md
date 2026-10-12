# FPGA 最终版本基线审计

## 1. 冻结对象

数字 IC 预研冻结的是 `rtl_version4` 的**译码功能核**，不是 AX7035 板级系统。

| 项目 | 冻结值 |
|---|---|
| 码参数 | `N=38, K=25, M=13, E=95` |
| 算法 | Flooding Min-Sum |
| 迭代 | 默认 6，可由 4-bit 端口配置 |
| 消息格式 | 6-bit Q4.1，范围 `-32..+31`（存储整数） |
| 累加 | 8 bit，输出饱和回 6 bit |
| 边权 | `DEPLOYED=1`，首 95 路算术右移实现 0.5 |
| 图 | `ldpc_graph.vh` 固定连接 |
| 矩阵运算 | 片上 A2/A5 稀疏加法器 |
| FPGA 最快已收敛点 | XC7A35T 上 36 MHz，WNS `+0.537 ns` |
| FPGA 资源 | 约 5319 LUT、1829 FF、333 CARRY4（只作结构线索） |

冻结源来自工作树，源文件哈希见 `manifest/FPGA_BASELINE_SHA256.txt`。仓库 HEAD 为 `f95241f`；工作树另有用户未提交文件，因此以哈希而非“仓库完全干净”作为可追溯依据。

## 2. 可以相信的证据

1. Python 浮点金标与 MATLAB 母源：200 帧最终硬判决 0 不一致。
2. Q4.1 量化：相对浮点平均约 0.093 dB、最大约 0.154 dB 的已测代价。
3. v4 RTL 与 Q4.1 模型：20 帧 x 6 轮、每行 38 个 posterior + hard + syndrome，0 不一致。
4. `ce=1` 与 `ce` 每 4 拍：逐位输出一致，说明 v4 的 CE 只改变节拍。
5. FPGA 36 MHz 布局布线：时序收敛；50 MHz 单周期探针失败，关键路径为 `u_mvm/x -> u_dec/beta`。

这些证据足以支持“以 v4 为 ASIC 功能金标”，但不能支持“ASIC 也有相同频率、面积或功耗”。

## 3. 周期数审计与报告勘误

每轮的有效时钟推进为：

```text
ISSUE_A2 -> MVM capture -> WAIT_A2 consume
         -> ISSUE_A5 -> MVM capture -> WAIT_A5 consume
```

从 `S_IDLE` 接受 `start` 的边沿到 `S_DONE` 把 `result_valid` 置 1，共 **37 个有效时钟周期**；连续帧最短启动间隔还取决于接口封装是否允许结果消费与下一帧启动重叠。

原报告使用 `20 帧 / 7705 ns = 385.25 ns/帧`，但对应的 v4 位精确 TB 时钟是 **100 MHz（10 ns）**，不是 12.5 MHz。`$finish @37230 ns` 同时覆盖 `ce=1` 和 `ce/4` 两个 pass，也与约 37 个有效周期/帧一致。

正确的固定 6 轮核指标为：

| 有效频率 | 时延（37 周期） | 帧率 | 信息吞吐（25 bit） | 码字吞吐（38 bit） |
|---:|---:|---:|---:|---:|
| 12.5 MHz | 2.960 us | 0.338 Mframe/s | 8.45 Mbit/s | 12.84 Mbit/s |
| 25 MHz | 1.480 us | 0.676 Mframe/s | 16.89 Mbit/s | 25.68 Mbit/s |
| 36 MHz | 1.028 us | 0.973 Mframe/s | 24.32 Mbit/s | 36.97 Mbit/s |

因此原报告中的 65/130/187 Mbit/s 以及由 385/193/134 ns 推导的 Eb 不能作为 ASIC 立项目标。

若暂时沿用 FPGA 报告的总功耗数字，且仅用于纠正算术口径：

- ce4：`0.082 W x 2.960 us / 25 = 9.71 nJ/information-bit`；
- clk36：`0.101 W x 1.028 us / 25 = 4.15 nJ/information-bit`。

这两个数仍不能转成 ASIC 功耗预测。

## 4. SAIF 的额外边界

- ce4 的板级仿真使用 50 MHz 时钟、核每 4 拍更新，激励频率与目标一致。
- clk36 工程的时序约束是 36 MHz，但 `tb_saif_board_v4.v` 固定产生 50 MHz 时钟；其 SAIF 内部翻转率与 36 MHz 目标不完全同口径。clk36 的 0.030 W 动态功耗需要按 36 MHz 重跑或严谨归一化。
- 当前目录里的 `ldpc_decode_v4.saif` 时长为 760 ns，符合约 38 个 50 MHz 仿真周期；文件会被不同档运行覆盖，不能仅凭文件名判断档位。

ASIC 阶段必须为每个频率/网表单独保存 VCD/SAIF，并把时钟周期、有效窗口、帧数、向量集写入 manifest。

## 5. ASIC 迁移时删除或替换

| FPGA 内容 | ASIC 处理 |
|---|---|
| `ldpc_board_top.v` 的 UART/KEY/LED/消抖/POR | 不进入译码 IP；由 SoC 总线或芯片 IO 子系统承担 |
| RTL `ce` 多周期运行 | A0 先固定 `ce=1`；低功耗版本改用标准 ICG + scan bypass |
| XDC 与 `set_multicycle_path` | 删除；改为 ASIC SDC，默认全部功能路径单周期 |
| LUT/CARRY4/BRAM/DSP 报告 | 不做 ASIC 面积换算 |
| FPGA 静态/动态功耗 | 不做 ASIC 功耗换算 |
| FPGA 异步复位 | 进入 DFT/RDC 评审，决定保留或同步释放 |

## 6. 编译单元可移植性

`ldpc_params.vh` 在模块内部声明 localparam，却使用了全局 ``LDPC_PARAMS_VH`` include guard。若 `ldpc_minsum.v` 与 `ldpc_decoder.v` 被放入同一个 Verilog compilation unit，先编译的模块会定义 guard，后编译模块的参数/状态常量会被全部跳过。

A0 为保持源哈希不变，脚本采用逐文件独立 `analyze/xvlog`。M1 应把参数拆成无 guard 的模块内头文件或 SystemVerilog package，再用逐位回归和 LEC 证明只做了可移植性重构。

