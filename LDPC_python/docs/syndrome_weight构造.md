# syndrome_weight：硬判决之后还剩几条校验没过

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [_clip](_clip构造.md) · 下一篇 [decode](decode构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `syndrome_weight()`。  
MATLAB 金标：[ldpc_fpga_step.m](../../LDPC_matlab/LDPC/ldpc_fpga_step.m) 里 `nnz(mod(H*hardBits,2))`。

H 从哪来：[parity_check_matrix构造.md](parity_check_matrix构造.md)  
硬判决：`posterior < 0` 为比特 1，A5 之后、[_clip](_clip构造.md) 之后做。

---

## 题目在问什么

合法码字 `c`（38 个 0/1）必须满足：

```text
H c  ≡  0   (mod 2)
```

H 是 13×38。左边得到 13 个校验结果。全是 0，这 13 条方程都过了。

本函数问的是：**现在这 38 个硬比特，有几条方程没过？** 返回一个整数，0 到 13。

这叫伴随式重量（syndrome weight）。重量 0 表示已经是合法码字（相对这张 H）。不是 0 也不一定译码失败到不能用，只是还有校验没对齐。`decode()` 每轮 A5 后算一次，trace 里能看见有没有往 0 掉。

---

## 思路

就一行，三步：

```text
hard_bits 收成 0/1 整数
    ↓
H @ hard_bits          普通整数矩阵乘，得到 13 个数（可能是 0,1,2,...）
    ↓
% 2                    模 2，变回 GF(2) 上的校验结果
    ↓
有几个非零              没过的方程条数
```

为什么先整乘再模 2？在 GF(2) 上加法是异或，乘法是 AND。整数加法里「三个 1 加出 3，3%2=1」和「三个 1 异或出 1」一样。H 是 0/1，这条路和逐行异或等价，写法更短。

`count_nonzero` 数 13 维结果里有几个 1。`int(...)` 把 numpy 标量收成 Python int，方便写进 JSON / 打印。

---

## 模拟一遍

小 H（2×3）和两个码字：

```text
H = [[1, 1, 0],
     [1, 0, 1]]
```

合法：`c = [1, 1, 1]`（列 0 和列 1 在第一行，1+1=0；列 0 和列 2 在第二行，1+1=0）

```text
H c = [0, 0]  →  weight = 0
```

翻错一个比特：`c = [1, 1, 0]`

```text
第一行 1+1+0 = 0
第二行 1+0+0 = 1   →  weight = 1
```

真码是 13 条方程、38 个比特。全对是 0；翻错的比特会让它参加过的那些校验变成 1，重量等于这些校验里有几条被弄脏（还受其它错位抵消影响，所以重量不是错比特个数）。

---

## 完整代码（逐行）

```python
def syndrome_weight(h, hard_bits):
    return int(np.count_nonzero((h @ np.asarray(hard_bits, dtype=np.int64)) % 2))
```

`decode()` 里：

```python
hard_bits = posterior < 0
syn = syndrome_weight(graph["H"], hard_bits)
```

`posterior < 0` 得到的是 bool。转 `int64` 后 True→1、False→0，才能和 H 做模 2 乘。

---

## 大家容易忽略的点

* **这不是 Min-Sum，也不是 A2。** 软信息已经变成 0/1 了。只检查硬判决和 H 一不一致。
* **重量不是误比特数。** 一个错比特会弄脏它度数那么多条校验，两条错还可能在同一条校验上抵消。0 只说明「像合法码字」，不证明一定是发的那一个（短码也有别的合法码字）。
* 必须用 **同一张 H**。换边顺序的 A2 对不上时，H 仍是 `parity_check_matrix()` 那张 13×38。这里不经过边表。
* `h @ v` 要的是列向量语义。`hard_bits` 长度必须是 38。长度 95 是边，会维度错误。
* 模 2 之前不要先把乘积当 LLR。那是整数个数，%2 才是校验。

---

## 总结

```text
38 个硬比特
    ↓
H(13×38) 模 2 乘
    ↓
13 个校验结果里有几个 1
```

返回 0 表示这轮硬判决满足所有校验方程。译码器拿它当「图上的点有没有对上方程」，不拿它当 BER。整轮循环见 [decode构造.md](decode构造.md)。
