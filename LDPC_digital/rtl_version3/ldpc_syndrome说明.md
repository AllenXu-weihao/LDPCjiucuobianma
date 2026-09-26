# `ldpc_syndrome`：伴随式计算

源文件：`rtl_version3/ldpc_syndrome.v`。组合逻辑，无时钟。MATLAB 里对应 `WAIT_A5` 之后的 `nnz(mod(H * hardBits, 2))`。

## 算什么

合法码字满足 **H c ≡ 0 (mod 2)**。H 是 13×38，c 是刚写完的 38 个硬判决。每一行做一次模 2 点积，得到 13 个校验方程是否成立。

- `hard_bits[i] = 1` 表示第 i 个变量判成比特 1（后验 LLR < 0）。
- `syndrome_bits[c] = 1` 表示第 c 个校验方程不满足。
- `syndrome_weight` 是这 13 位里 1 的个数，范围 0…13，用 4 bit 够装。为 0 表示当前硬判决是合法码字。

这个模块 **不改正错误**。它只报告这一轮后验硬判之后，图还剩多少条不满足的校验。纠错发生在前面的 A2 / Min-Sum / A5。

## 端口

| 信号 | 方向 | 宽度 | 含义 |
|---|---|---|---|
| `hard_bits` | in | 38 | 变量 0…37 的硬判决，bit0 = 变量 0 |
| `syndrome_bits` | out | 13 | 校验 0…12 的奇偶结果，bit0 = check 0 |
| `syndrome_weight` | out | 4 | `syndrome_bits` 的汉明重量 |

## 每一行在硬件里怎么写

第 c 行等价于：

```text
syndrome_bits[c] = XOR  { hard_bits[i]  |  H[c,i] = 1 }
```

Verilog 写成：

```verilog
syndrome_bits[c] = ^(hard_bits & ldpc_h_row(4'dc));
```

1. `ldpc_h_row` 在 `ldpc_graph.vh` 里用常数给出 H 的第 c 行，38 bit，1 表示该变量连到这个校验节点。
2. 和 `hard_bits` 按位与，只留下这一行上的变量。
3. `^` 是整字缩减异或，也就是这些位的模 2 和。

13 行全部展开成常数下标 `syndrome_bits[0]` … `syndrome_bits[12]`，没有用整数循环变量去写位选左边。

重量是这 13 个 1 bit 零扩展后相加：

```verilog
syndrome_weight = {12'd0, syndrome_bits[0]} + … + {12'd0, syndrome_bits[12]};
```

综合成一棵很小的加法树。最大和是 13，低 4 位就是重量。

## 为何展开成 13 条赋值

更早的写法是 `for (c = 0; c < 13; c = c + 1) syndrome_bits[c] = parity;`。综合结果正确，`syndrome_weight` 在仿真里也一直对。

XSim 2018.3 行为仿真里，用 **整数循环变量做位选左边** 会把 13 个位写成同一个值：check0 的奇偶被复制 13 份，总线变成全 0 或全 1（十进制 0 或 8191 = 13'h1FFF）。数据通路（后验、硬判决）不受影响。

v3.1 改成常数索引后，逻辑与循环版等价，综合不变，行为仿真与 Python Q4.1 金标 120 行 syndrome 字段一致。

## 在译码器里何时算

`ldpc_decoder` 在 `S_WAIT_A5` 里用本拍刚得到的后验更新 `hard_bits`。`ldpc_syndrome` 是组合的，输入一变输出马上变。若以后做“伴随式为 0 就提前结束”，比较必须用 **这一拍刚写入的** `hard_bits`，不能用上一拍已经打进寄存器的旧重量。

KEY1 全 +2 时硬判决全 0，H×0 = 0，重量为 0。
