# recover_edge_scale：从两张 A5 里把 0.5 抠出来

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [validate_matrices](validate_matrices构造.md) · 下一篇 [check_node_min_sum](check_node_min_sum构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `recover_edge_scale()`。

上一篇 [load_matrices构造.md](load_matrices构造.md) 读完四个 CSV 就会调用本函数。  
0.5 为什么能挪到输入：[0.5从矩阵挪到输入.md](0.5从矩阵挪到输入.md)

---

## 题目在问什么

MATLAB 把边权 **吸收进矩阵前 95 行**，没有另存一个长度为 95 的数组。Python 的 endpoint 路径却需要这个数组：先做 `0.5 × beta`，再乘全 1 矩阵。

所以要从已经读进来的两张 A5 里 **反推** 每条边的系数：

```text
输入：A5_all_one、A5_multivalue   都是 133×38
输出：edge_scale                  长度 95
```

当前码 95 个值都是 0.5。函数按「每个格子单独比」写，将来边权不统一也能用。

---

## 思路

结合律是：

```text
beta × (scale × A_的前95行)  =  (beta × scale) × A_的前95行
```

多值矩阵 = 全 1 矩阵的前 95 行乘了 `diag(scale)`。所以：

```text
A5_multivalue[e, j]  =  scale[e]  ×  A5_all_one[e, j]
```

只要知道第 `e` 行哪个位置非零，两边相除就得到 `scale[e]`。

为什么用 **A5 而不是 A2**？

A5 的前 95 行（消息行）每一行对应一条边，这一行 **只有一个 1**：这条边属于哪个比特，就只在那一列非零。一列一个商，不会歧义。

A2 的消息行一行可能有多个 1（同一比特的 peers），每个非零格子的比值应该相同，但要先检查一致性。A5 更干净，所以从 A5 抠。

注释里那句 *Every message row has exactly one active A5 connection* 说的就是这件事。

---

## 模拟一遍

边 e=0 属于比特 3。A5 第 0 行只有列 3 非零：

```text
A5_all_one   第0行:  ... 0, 1, 0 ...     列3是 1
A5_multivalue第0行:  ... 0, 0.5, 0 ...   列3是 0.5
```

```text
cols = [3]                         非零只有一个
scale[0] = 0.5 / 1 = 0.5
```

若某一行出现两个 1，不是「一条边对应一个比特」，图坏了，直接抛错。  
若除出来是 0 或 NaN/Inf，系数非法，也抛错。

95 条边扫完，得到长度为 95 的 `edge_scale`。`decode()` 的 endpoint 路径做：

```text
x = [edge_scale * beta, Lch]
```

---

## 完整代码（逐行）

```python
def recover_edge_scale(matrices):
    """Recover the 95 row scales absorbed into multivalue A5."""
    base = matrices["A5_all_one"]
    deployed = matrices["A5_multivalue"]
    scale = np.zeros(EDGE_COUNT, dtype=np.float64)
    for edge in range(EDGE_COUNT):
        cols = np.flatnonzero(base[edge] != 0)   # 这一行哪些列非零
        if cols.size != 1:
            raise ValueError("A5 message row %d must contain one connection" % edge)
        j = int(cols[0])
        scale[edge] = deployed[edge, j] / base[edge, j]
    if np.any(~np.isfinite(scale)) or np.any(scale == 0):
        raise ValueError("edge scale contains non-finite or zero values")
    return scale
```

只扫前 95 行：`range(EDGE_COUNT)`。后 38 行是 Lch，两侧都是 1，没有边权。

---

## 大家容易忽略的点

* **这不是译码。** 不碰 Min-Sum，只从矩阵里读系数。
* **用 A5 的消息行，不用 A2，也不用后 38 行。** 后 38 行比值恒为 1，当边权会错。
* **`base[edge] != 0` 找的是列。** A5 一行 38 列对应 38 个比特。恰好一个非零，那个列号就是这条边所属的比特。
* 除法两边必须是 **同一个格子**。不要拿多值的第 e 行最大值去除全 1 的行和。
* 当前冻结值全是 0.5，但不该在代码里写死 `scale[:] = 0.5`。从矩阵抠，才能发现 MATLAB 导出和 Python 图不一致。
* `load_matrices` 已经 `validate_matrices` 过再进来。本函数额外保证「一行一个连接」和「商有限且非零」。

---

## 总结

```text
A5 第 e 行只有一个非零
    ↓
scale[e] = 多值格子 / 全 1 格子
    ↓
95 个数，当前全是 0.5
    ↓
endpoint 路径：输入先乘 scale，矩阵用 all_one
```

边权从矩阵里拿回来，0.5 才能从格子挪到输入上，两路 `x @ A` 才逐元素相等。
