# LDPC MATLAB代码流程与HE-100端点差分映射

## 1. 本文对应的代码

MATLAB 目录：[LDPC_matlab/LDPC](../../LDPC_matlab/LDPC/)

`A2_multivalue` / `A5_multivalue` 由 [export_ldpc_matrices.m](../../LDPC_matlab/LDPC/export_ldpc_matrices.m) 写出。一键入口是 [build_ldpc_folder.m](../../LDPC_matlab/LDPC/build_ldpc_folder.m)（内部先调导出，再跑两条 CPU 自检）。

默认写到 MATLAB 侧 [LDPC_matlab/LDPC/matrices/](../../LDPC_matlab/LDPC/matrices/)；本目录 Python 对照用的是复制过来的 [LDPC_python/matrices/](../matrices/)。

| 文件 | 作用 | 执行位置 |
|---|---|---|
| [build_ldpc_folder.m](../../LDPC_matlab/LDPC/build_ldpc_folder.m) | 导出矩阵并运行两条CPU自检路径 | 离线MATLAB |
| [export_ldpc_matrices.m](../../LDPC_matlab/LDPC/export_ldpc_matrices.m) | 从部署包导出A2/A5全1版和多值版 | 离线MATLAB |
| [ldpc_fpga_init.m](../../LDPC_matlab/LDPC/ldpc_fpga_init.m) | 初始化FPGA状态、迭代次数和95个beta寄存器 | FPGA控制参考 |
| [ldpc_fpga_step.m](../../LDPC_matlab/LDPC/ldpc_fpga_step.m) | 译码状态机：A2、Min-Sum、A5、判决和迭代 | FPGA控制参考 |
| [ldpc_check_node_minsum_fpga.m](../../LDPC_matlab/LDPC/ldpc_check_node_minsum_fpga.m) | 校验节点符号积、最小值、次小值 | FPGA数字逻辑 |
| [ldpc_array_mvm.m](../../LDPC_matlab/LDPC/ldpc_array_mvm.m) | `x × A`的软件阵列接口 | 上板后替换为HE-100接口 |
| [run_ldpc_fpga_example.m](../../LDPC_matlab/LDPC/run_ldpc_fpga_example.m) | request/valid握手调用范例 | MATLAB验证平台 |

矩阵规模：

```text
H  : 13 × 38
A2 : 133 × 95
A5 : 133 × 38

133个输入 = 95个边消息beta + 38个信道LLR
```

H / 边表 / 邻接表 / A2·A5 怎么构造：[LDPC图的存储与构造.md](LDPC图的存储与构造.md)（[可视化 HTML](LDPC图的存储与构造.html)）。

当前本地CSV实际有效权重只有：

```text
0、0.5、1
```

- A2多值版：154个`0.5`、95个`1`，其余为0；
- A5多值版：95个`0.5`、38个`1`，其余为0；
- `0.5`全部位于前95个消息输入行；
- 后38个信道LLR输入行保持`1`。

**上板采用的权重方案不是把 0 / 0.5 / 1 直接写成中间 int4。** 0.5 先等价挪到输入端（beta 右移一位），阵列里只写稀疏连接的逻辑 **0/1**。物理上用 int4 **极端值 `-8` 与 `7`** 做相邻列差分，读出后再做差映射回逻辑 0/1。详见第 4、5 节。

可视化（点列对照）：[0.5从矩阵挪到输入.html](0.5从矩阵挪到输入.html)。文字说明：[0.5从矩阵挪到输入.md](0.5从矩阵挪到输入.md)。

## 2. 整体译码流程图

```mermaid
flowchart TD
    A[输入38个信道LLR] --> B[IDLE: 锁存LLR]
    B --> C[beta清零, iteration=1]
    C --> D[ISSUE_A2: 拼接95个beta和38个LLR]
    D --> E[阵列A2: 133乘95]
    E --> F[WAIT_A2: 得到95个alpha]
    F --> G[数字Min-Sum校验节点]
    G --> H[得到95个beta]
    H --> I[ISSUE_A5: 拼接95个beta和38个LLR]
    I --> J[阵列A5: 133乘38]
    J --> K[WAIT_A5: 得到38个posterior LLR]
    K --> L[硬判决 posterior小于0]
    L --> M[计算H乘hardBits的校验综合]
    M --> N{达到设定迭代数?}
    N -- 否 --> O[iteration加1]
    O --> D
    N -- 是 --> P[DONE: 输出25个信息位和综合重量]
```

这里RRAM只承担两个线性算子：

```text
alpha     = [beta, Lch] × A2
posterior = [beta, Lch] × A5
```

校验节点Min-Sum、硬判决、综合检查及迭代控制仍由FPGA数字逻辑完成。

## 3. 每个MATLAB函数讲了什么

### 3.1 [`export_ldpc_matrices.m`](../../LDPC_matlab/LDPC/export_ldpc_matrices.m)

写出四份 CSV（本目录副本）：

- [ldpc_A2_all_one.csv](../matrices/ldpc_A2_all_one.csv)
- [ldpc_A5_all_one.csv](../matrices/ldpc_A5_all_one.csv)
- [ldpc_A2_multivalue.csv](../matrices/ldpc_A2_multivalue.csv)
- [ldpc_A5_multivalue.csv](../matrices/ldpc_A5_multivalue.csv)

MATLAB 原件在 [LDPC_matlab/LDPC/matrices/](../../LDPC_matlab/LDPC/matrices/)。

输入参数：

- `outputDir`：矩阵输出目录；
- `deploymentFile`：包含训练后部署参数的MAT文件。

处理过程：

```mermaid
flowchart LR
    A[读取deployment] --> B[取得全1 A2/A5]
    B --> C[读取95个ldpcCheckScale]
    C --> D[生成95乘95对角edgeScaleMatrix]
    D --> E[缩放A2前95行]
    D --> F[缩放A5前95行]
    E --> G[导出A2_multivalue]
    F --> H[导出A5_multivalue]
    G --> I[保存MAT/CSV/manifest]
    H --> I
```

核心等价关系是：

```text
beta × (edgeScale × A_message)
=
(beta × edgeScale) × A_message
```

这条结合律也是端点差分方案的基础。可视化：[0.5从矩阵挪到输入.html](0.5从矩阵挪到输入.html)。

### 3.2 `ldpc_fpga_init(packageFile, iterations, mode)`

输入参数：

- `packageFile`：包含矩阵、H、连接表和控制参数的部署包；
- `iterations`：固定译码迭代次数，默认6；
- `mode`：`baseline`或`deployed`。

输出为状态结构体，包含：

```text
phase, iterations, iteration, Lch,
betaInput[95], posterior[38], hardBits[38], syndromeWeight
```

### 3.3 `ldpc_fpga_step(state, in)`

这是主状态机，每次调用只推进一个握手阶段。

| phase | 输入 | 操作 | 输出/下一状态 |
|---|---|---|---|
| `IDLE` | `start,Lch` | 锁存LLR、beta清零 | `ISSUE_A2` |
| `ISSUE_A2` | 无 | 组织133个阵列输入 | `requestValid,A2` |
| `WAIT_A2` | `mvmValid,mvmData` | Min-Sum并更新beta | `ISSUE_A5` |
| `ISSUE_A5` | 无 | 组织133个阵列输入 | `requestValid,A5` |
| `WAIT_A5` | `mvmValid,mvmData` | 后验LLR、判决、综合 | 下一轮或`DONE` |
| `DONE` | 无 | 保持最终结果有效 | `resultValid` |

### 3.4 `ldpc_check_node_minsum_fpga(alpha, byCheck)`

对每个校验节点：

1. 取出该校验节点连接的全部边消息；
2. 计算全部符号的乘积；
3. 找最小绝对值和次小绝对值；
4. 向目标边输出时排除目标边自身；
5. 得到95个新的`betaRaw`。

这部分包含比较、符号异或和选择器，不适合直接映射为当前RRAM线性乘加，保留在FPGA中更合理。

### 3.5 `ldpc_array_mvm(ldpcPackage, stage, x, mode)`

当前只是MATLAB软件乘法：

```text
y = x × A
```

上板后，这个接口应被替换为：

```text
输入量化/缩放
  -> DAC或输入脉冲
  -> RRAM阵列乘加
  -> ADC读出
  -> 相邻列做差
  -> 标定与定点恢复
```

### 3.6 `run_ldpc_fpga_example(mode, iterations, Lch)`

它模拟顶层控制器的`request/valid`握手。每当状态机发出A2或A5请求，就调用
`ldpc_array_mvm`产生返回数据，再将`mvmValid`送回状态机。

## 4. 为什么当前0.5权重不应直接写成中间int4码

直接线性量化有两个候选：

```text
0, 0.5, 1 -> 0, 3, 6   比例精确，但未使用最大端点
0, 0.5, 1 -> 0, 4, 7   摆幅更大，但4/7不等于0.5
```

第二种方案会把0.5变成约0.571，产生约14.3%的相对比例误差。第一种方案数学准确，
但3和6是中间阻态，通常不如端点`-8/7`容易写稳。

本矩阵有一个更好的严格等价变换：所有0.5都在消息行。因此：

```text
[beta, Lch] × A_multivalue
=
[0.5×beta, Lch] × A_all_one
```

点开对照：[0.5从矩阵挪到输入.html](0.5从矩阵挪到输入.html)（[说明 md](0.5从矩阵挪到输入.md)）。

也就是说：

- FPGA先对95个beta做`×0.5`，定点实现可用算术右移；
- RRAM只保存稀疏的0/1连接；
- 不再要求RRAM稳定保存0.5对应的中间阻态；
- CPU直接多值路径和端点等价路径可以逐元素严格比较。

如果未来95条边权不再统一为0.5，而是多个训练值，则仍可将每条边的比例放到输入端，
但FPGA需要95个逐边定点缩放系数；届时再讨论系数量化位宽。

## 5. HE-100端点差分物理映射

**当前板端实际采用：差分 `-8/7` 极端值写入逻辑 0/1，两列做差后再映射回 0/1。**

不写中间阻态。一个逻辑权重占相邻两个物理列：

```text
逻辑 1 -> 左列  7，右列 -8，列差 +15
逻辑 0 -> 左列 -8，右列 -8，列差   0
```

代码里仍保留对称的 `-1 -> [-8, 7] -> 列差 -15`，便于以后带符号矩阵；**现有压缩 A2/A5 的非零连接全部是 `+1`，有效位置只写 `[7, -8]`。**

读回后用左列减右列恢复：

```text
列差              = left_readback - right_readback
effective_weight  = 列差 / 15
```

理想情况下逻辑 1 的列差是 +15，逻辑 0 的列差是 0。

### 功能判定（已压到模拟容差 2）

后续权重要进模拟乘加，列差幅度本身会进结果，所以判定比原先的 `+10 / 5` 更紧：相对理想列差的绝对值不超过 **2**。

```text
逻辑 1 理想列差 +15：列差 >= +13 判为 1
逻辑 0 理想列差   0：列差绝对值 <= 2 判为 0
逻辑-1 理想列差 -15：列差 <= -13 判为 -1（当前矩阵不用）
其余区间            -> 不确定，模拟上也不算过
```

单个物理 cell 仍允许略偏离 `7/-8`，但两列差分必须落在理想值 ±2 以内。即使分类为 1，列差 11 相对 15 仍有 4 的幅度误差，不能当模拟权重用。

模拟有效权重：

```text
effective_weight = actual_difference / 15
验收：|actual_difference - target_difference| <= 2
```

### 为什么用极端值差分

- 只使用间隔最大、通常更好写稳的两个端点阻态 `-8` 和 `7`；
- 公共读出偏置会在相邻列相减时部分抵消；
- 单个 cell 不必精确等于 7 或 -8，但两列差分必须落在理想值 ±2 以内。

## 5.1 设定权重在哪，实际权重在哪

**设定（目标）权重**不在阵列里，而在布局目录：

```text
LDPC_python/prepared_endpoint_layout/
  layout.json
  A2_0_63_target.csv / .npy     int4 目标 [7,-8] 或 [-8,-8]
  A2_64_94_target.csv / .npy
  A5_0_37_target.csv / .npy
  *_used_pair_mask.npy          哪些差分对真正参与乘加
```

逻辑 0/1 来自 MATLAB 全 1 连接矩阵，再压缩后按端点映射得到上面的 int4 目标：

```text
LDPC_python/matrices/ldpc_A2_all_one.csv
LDPC_python/matrices/ldpc_A5_all_one.csv
```

**实际（读回）权重表**只放在 `weight_actually`：

```text
LDPC_python/results/weight_actually/<时间戳>/
  01_target/     本次对照用的设定表副本
  02_actual/     三次读回和中位数 int4 表
  03_compare/    逐对差分表 *_pair_table.csv 和 summary_table.csv
```

## 6. 稀疏压缩与物理地址

A2每列只有1至3个非零连接，A5每列只有2至4个非零连接。Python端先对每列去零，
保存原始行号，再把有效权重从列顶排列。

端点差分后，一个逻辑列占两个物理列。当前建议布局：

```text
A2逻辑列 0..63  -> addr [0,0,3,128]
A2逻辑列64..94  -> addr [3,0,3,62]
A5逻辑列 0..37  -> addr [6,0,4,76]
```

```mermaid
flowchart LR
    A[原始稀疏A2/A5] --> B[逐列删除0]
    B --> C[保存rows_pad与col_height]
    C --> D[每个逻辑列扩展成左右端点列]
    D --> E[A2分成64列和31列两块]
    D --> F[A5形成38列一块]
    E --> G[写入HE-100并读回]
    F --> G
```

计算某个逻辑输出列时：

```text
1. 用rows_pad从133维输入中取出该列需要的1至4个数；
2. 对对应的相邻两列调用calculate；
3. 计算left_output - right_output；
4. 用正负输入各读一次并相减，抑制固定偏置；
5. 多次读出取平均；
6. 使用A2/A5各自的线性标定系数恢复CPU量纲。
```

这种压缩方式节省阵列面积，但每轮仍需95次A2列计算和38次A5列计算，适合先做正确性
验证。若以后追求吞吐率，应研究稠密分块或将具有相同输入索引的列分组并行。

## 7. Python配套代码

Python目录：`LDPC_python`

- `ldpc_reference.py`：重建H和边顺序，加载四个CSV，执行两条等价CPU路径；
- `ldpc_rram_endpoint.py`：准备 `-8/7` 端点布局、写后读回、功能误差统计及可选RRAM后端；
- `dump_weight_actually.py`：只读 `get_weight_int4`，把阵列实际权重存到 `results/weight_actually`；
- `run_selftest.py`：验证MATLAB多值路径与端点等价路径逐迭代一致；
- `README.md`：运行命令和安全说明。

代码上传板端不等于写RRAM。`ldpc_rram_endpoint.py`默认只生成映射；只有显式传入
`--execute`才会调用`set_weight_int4`。

## 8. 上板前后的实验顺序

```mermaid
flowchart TD
    A[CPU自检: 两条路径逐元素一致] --> B[生成端点布局 dry-run]
    B --> C[人工核对地址与目标权重]
    C --> D[显式execute写权重]
    D --> E[连续读回3次并保存中值]
    E --> F[统计严格cell误差和功能pair误差]
    F --> G[单独标定A2 MVM]
    G --> H[单独标定A5 MVM]
    H --> I[单帧逐迭代对照]
    I --> J[100帧冒烟BER/FER]
    J --> K[1000帧以上正式实验]
```

建议每次实验至少保存：

```text
代码快照、SHA256、矩阵CSV、端点目标、写前读回、三次写后读回、
列差、功能分类、输入向量、CPU MVM、RRAM原始ADC、标定后MVM、
逐迭代alpha/beta/posterior、BER、FER和平均迭代次数。
```

## 9. 当前已知限制

1. 本地目录中已有四个矩阵MAT/CSV，但没有README所述的完整
   `ldpc_fpga_package.mat`；Python版本因此按板端已核实的 `(38,25)` H矩阵重建
   `byCheck`，并用CSV逐元素验证A2/A5连接关系。
2. Python默认控制参数采用单位缩放、offset为0、damping为1、LLR裁剪50；如果原部署包
   中控制参数不同，应从原包导出JSON后覆盖。
3. 端点写入解决的是权重稳定性，不自动解决ADC增益、输入量化和饱和；A2与A5仍需
   分别做输入尺度、积分时间和线性标定实验。
4. 上传板端后本轮不自动烧录RRAM，避免覆盖已有实验权重。
