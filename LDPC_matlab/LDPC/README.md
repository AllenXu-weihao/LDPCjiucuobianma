# LDPC独立FPGA目录

这个目录只保留LDPC上板需要的矩阵、数字逻辑参考代码和调用示例，不包含
随机信道生成、Monte Carlo帧循环、BER画图和训练代码。

**MATLAB 是金标母源。** 逐文件原文 + 导读：

- 上一级 [`../LDPC_MATLAB母源导读.md`](../LDPC_MATLAB母源导读.md)
- 浏览器打开 [`../LDPC_MATLAB母源导读.html`](../LDPC_MATLAB母源导读.html)

Python / Verilog 与 MATLAB 不一致时，改实现，不改本目录 `.m`。

## 两套矩阵

|运行分支|A2规模|A2有效值|A5规模|A5有效值|
|---|---:|---|---:|---|
|全1基线|133×95|1|133×38|1|
|多值部署|133×95|0.5、1|133×38|0.5、1|

这里不再单独提供95×95的Wcheck。原来的95个逐边权重被吸收到A2、A5
前95个消息输入行中；后38个本地信道LLR输入行仍为1。因此多值版和全1版
的矩阵规模、输入端口、输出端口完全一致，可以用同一套地址发生器切换。

对应关系为：

```text
A2输入  = [95个上一轮beta, 38个信道LLR]  -> 95个alpha
A5输入  = [95个本轮beta,   38个信道LLR]  -> 38个后验LLR
```

当前冻结权重为0.5，所以消息行上的有效值是0.5，本地LLR行是1。未来95个
边权变成不同等级时，导出程序会把它们分别写入对应的A2/A5消息行。

0.5 挪到输入的可视化：[0.5从矩阵挪到输入.html](../../LDPC_python/docs/0.5从矩阵挪到输入.html)（[说明](../../LDPC_python/docs/0.5从矩阵挪到输入.md)）。

## 每个MATLAB代码对应的FPGA操作

|文件|对应硬件/操作|是否进入FPGA|
|---|---|---|
|`ldpc_fpga_init.m`|配置寄存器、状态寄存器、95个beta寄存器初始化|是|
|`ldpc_fpga_step.m`|主控制FSM，产生A2/A5阵列请求并控制迭代|是|
|`ldpc_check_node_minsum_fpga.m`|校验节点符号积、最小值、次小值、排除目标边|是，数字逻辑|
|`ldpc_array_mvm.m`|`y=x*A`阵列握手的软件参考|接口进入FPGA，乘法由忆阻器完成|
|`run_ldpc_fpga_example.m`|request/valid顶层调用范例|验证平台/上层调用|
|`export_ldpc_matrices.m`|从冻结部署包生成四个矩阵文件|不上板，离线工具|
|`build_ldpc_folder.m`|一键导出和自检|不上板，离线工具|

每个FPGA源文件内部也按照“阵列操作/数字操作/控制操作”添加了对应注释。

## 整体数据流程

```text
输入38个信道LLR
    |
    v
[控制0] 锁存LLR，beta清零，iteration=1
    |
    v
[阵列1] A2: [beta(95), LLR(38)] x A2(133x95)
    |
    v
[数字2] 95个alpha -> Min-Sum符号积/最小值/次小值 -> beta
    |
    v
[阵列3] A5: [beta(95), LLR(38)] x A5(133x38)
    |
    v
[数字4] 38个后验LLR -> 硬判决 -> Hx综合检查
    |
    +---- 未到迭代数：返回阵列1
    |
    +---- 达到迭代数：输出25个信息位和综合重量
```

`baseline`选择全1 A2/A5；`deployed`选择同尺寸多值 A2/A5。两条路径
使用完全相同的状态机。

## 导出和调用

```matlab
cd('C:/Users/123/Desktop/final/five_tasks/fpga/LDPC');

% 重新生成两套A2/A5，并执行全1和多值路径自检。
info = build_ldpc_folder();

% 全1矩阵运行6轮。
baseline = run_ldpc_fpga_example('baseline',6);

% 多值矩阵运行6轮。
deployed = run_ldpc_fpga_example('deployed',6);

% 输入真实的1x38信道LLR。
Lch = your_llr_vector;
result = run_ldpc_fpga_example('deployed',6,Lch);
decodedInformationBits = result.hardBits(1:25);
syndromeWeight = result.syndromeWeight;
```

矩阵文件位于`matrices/`：

- `ldpc_A2_all_one.mat/csv`：133×95全1有效边矩阵；
- `ldpc_A5_all_one.mat/csv`：133×38全1有效边矩阵；
- `ldpc_A2_multivalue.mat/csv`：133×95多值矩阵；
- `ldpc_A5_multivalue.mat/csv`：133×38多值矩阵；
- `ldpc_fpga_package.mat`：矩阵、连接表和控制参数的完整包。

这些`.m`文件是RTL/HLS实现的行为级参考。真正上板时，
`ldpc_array_mvm.m`需要替换为DAC—忆阻器阵列—ADC接口，其余状态机和
Min-Sum模块可按注释转换为Verilog/HLS。
