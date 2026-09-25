# LDPC MATLAB 配套 Python 与 HE-100 端点差分准备代码

本目录是LDPC任务的完整上板工作目录，对应 `LDPC_matlab/LDPC`，保留相同的
`(38,25)` LDPC、95条边、A2/A5两次阵列乘法和数字 Min-Sum 流程。

程序、原理解读、运行记录和实验结果都必须保存在本目录内，不能只留在板端终端或
散落到其他LDPC旧目录。

## 文件

- `ldpc_reference.py`：MATLAB流程的CPU参考实现。原理总讲：[docs/ldpc_reference讲解.html](docs/ldpc_reference讲解.html)。总装题解：[docs/decode构造.md](docs/decode构造.md)。
- `ldpc_rram_endpoint.py`：生成端点差分权重；默认只做 dry-run，只有显式加入
  `--execute` 才会写HE-100。函数说明目录：[docs/05_rram端点/00_阅读顺序与依赖.md](docs/05_rram端点/00_阅读顺序与依赖.md)。原理页：[docs/05_rram端点/ldpc_rram_endpoint讲解.html](docs/05_rram端点/ldpc_rram_endpoint讲解.html)。
- `run_selftest.py`：验证多值矩阵与“输入缩放+全1矩阵”严格等价。
- `matrices/`：从 MATLAB [export_ldpc_matrices.m](../LDPC_matlab/LDPC/export_ldpc_matrices.m) 导出后复制过来的四个 CSV（[A2_multivalue](matrices/ldpc_A2_multivalue.csv)、[A5_multivalue](matrices/ldpc_A5_multivalue.csv) 等）。流程说明见 [docs/MATLAB代码流程与HE100端点差分映射.md](docs/MATLAB代码流程与HE100端点差分映射.md)。
- `prepared_endpoint_layout/`：设定的端点 int4 目标权重、地址和行索引。
- `results/weight_actually/`：阵列上实际读回的权重表（npy/csv/逐对差分表）。
- `docs/`：**先读** [docs/00_阅读顺序与依赖.md](docs/00_阅读顺序与依赖.md)（调用树、四层顺序）。不要按侧边栏字母序往下点。
- `records/`：每次上传、自检、写权重和运行实验的人工可读记录。
- `results/`：实际实验产生的原始数组、JSON、CSV和图片；禁止只保存总结。

## 目录约定

```text
LDPC_python/
├── README.md
├── ldpc_reference.py
├── ldpc_rram_endpoint.py
├── run_selftest.py
├── matrices/
├── prepared_endpoint_layout/
├── docs/
├── records/
└── results/
```

## CPU自检

```bash
python3 run_selftest.py --matrix-dir matrices
```

预期输出包含 `SELFTEST_PASS`，并且两条路径后验LLR最大差为0或浮点舍入量级。

## 仅生成端点布局（不会写RRAM）

```bash
python3 ldpc_rram_endpoint.py \
  --matrix-dir matrices \
  --layout-dir prepared_endpoint_layout
```

## 真正写板（破坏性操作，必须显式授权）

```bash
python3 ldpc_rram_endpoint.py \
  --matrix-dir matrices \
  --layout-dir prepared_endpoint_layout \
  --chip-id 1 \
  --prog-cycle 480 \
  --readback-count 3 \
  --execute
```

当前布局占用：

```text
A2逻辑列0..63   -> [0,0,3,128]
A2逻辑列64..94  -> [3,0,3,62]
A5逻辑列0..37   -> [6,0,4,76]
```

每个逻辑输出使用相邻两列。当前非零连接均为`+1`，写成`[7,-8]`；压缩
填充位置写成`[-8,-8]`，但计算时只读取 `col_height` 指定的有效行。

注意：上传代码不等于写权重。上传后先运行CPU自检和dry-run，再单独决定是否执行
烧录与MVM校准。
