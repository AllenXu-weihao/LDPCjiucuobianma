# LDPC 数字 IC 设计预研包

日期：2026-10-12  
来源：`LDPCjiucuobianma/LDPC_digital/rtl_version4`  
预研对象：固定 `(38,25)` LDPC、Flooding Min-Sum、6-bit Q4.1、默认 6 轮迭代的纯数字译码核。

## 当前结论

FPGA v4 的**功能基线可以继承**，但板级外壳和既有性能结论不能原样搬到 ASIC：

- 可继承：Q4.1 位宽、饱和规则、H 图连接、A2/A5 稀疏运算、Min-Sum、6 轮状态机；v4 已有 RTL 与定点模型逐字段等价证据。
- 不继承：UART、按键/LED、FPGA POR、XDC、Artix-7 的 LUT/CARRY4/静态功耗和 clock-enable 多周期约束。
- ASIC 基线采用单时钟、`ce=1`，外加 `in_valid/in_ready` 与 `out_valid/out_ready` 封装；功能核本身不改算法。
- 原 v4 报告把 100 MHz 行为仿真的约 `385 ns/帧` 错标成 12.5 MHz 时延。按 RTL 状态机，`start` 接受到 `result_valid` 是 **37 个有效时钟周期**。因此 12.5/25/36 MHz 的正确时延分别约为 2.960/1.480/1.028 us。
- 未给出 PDK、标准单元库、PVT、目标频率和 IO 方案前，不能形成可信的 ASIC PPA 结论。

## 目录

```text
rtl/                         冻结的 FPGA v4 功能核 + ASIC 握手封装
tb/                          v4 金标向量与仿真说明
constraints/                 预研用 SDC 模板（100 MHz 起扫）
scripts/                     源码预检、文件清单、综合模板
manifest/                    FPGA v4 基线 SHA-256
docs/00_FPGA基线审计.md       基线、证据与性能勘误
docs/01_数字IC架构预研.md     ASIC 架构、边界、优化路线
docs/02_验证与签核计划.md     从 RTL 到签核的验证门禁
docs/03_PPA实验矩阵与里程碑.md PPA 扫描与阶段交付物
```

## 先做什么

1. 决定工艺与库：节点、标准单元库、典型/最差/最好角、工作电压、温度。
2. 决定芯片边界：独立芯片还是 SoC 内部 IP；228-bit LLR 是否走片内总线/SRAM，而不是封装 IO。
3. 用 A0 原样核完成 lint、RTL 回归、综合和 STA，得到第一版 ASIC 基线。
4. 只在 A0 过门禁后试 A1 流水化，优先切开 `MVM -> Min-Sum -> beta` 关键路径。
5. 早停、5-bit、时钟门控分别作为独立实验，不与流水化一次性混改。

## 快速预检

PowerShell：

```powershell
Set-Location C:\Users\123\Desktop\LDPC_ICdesign
.\scripts\precheck.ps1
```

若本机安装了 Vivado 2018.3，可做 Verilog 语法检查：

```powershell
.\scripts\xvlog_compile.ps1
```

必须逐文件编译：冻结源的 `ldpc_params.vh` 含编译单元级 include guard；把所有 `.v` 放进一次 `xvlog` 会让后续模块看不到模块内 localparam。脚本已规避，并把头文件重构留作 LEC 保护下的 ASIC 清理项。

## 状态

- 已完成：Stage 0 基线冻结、周期审计、ASIC 边界定义、约束/综合模板、验证计划；ASIC wrapper 已通过 Vivado 编译/展开及 37 周期冒烟仿真。
- 尚未完成：ASIC 标准单元综合、STA、门级仿真、DFT、功耗反标、布局布线。
- 阻塞输入：工艺库/PDK、目标频率、面积或功耗优先级、芯片接口形式。

