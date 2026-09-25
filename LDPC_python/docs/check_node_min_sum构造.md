# check_node_min_sum：校验节点 Min-Sum（数字逻辑，不进阵列）

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [recover_edge_scale](recover_edge_scale构造.md) · 下一篇 [_clip](_clip构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `check_node_min_sum()`。  
MATLAB 金标：[ldpc_check_node_minsum_fpga.m](../../LDPC_matlab/LDPC/ldpc_check_node_minsum_fpga.m)

`by_check` 从哪来：[graph_metadata构造.md](graph_metadata构造.md)  
A2 刚算出的 `alpha` 从哪来：[construct_all_one_matrices构造.md](construct_all_one_matrices构造.md)

---

## 题目在问什么

输入 `alpha`，长度 95，每条边上变量节点送来的消息。  
输出 `beta`，长度 95，每条边上校验节点送回去的消息。

对每个校验节点，用它邻接表里那几条边，做一次 **Min-Sum**：

```text
beta[e] = (其它边符号的乘积)  ×  (其它边幅度的最小值)
```

这是 BP 校验节点的廉价近似：乘法换成符号异或，tanh 换成取最小绝对值。

**不在 RRAM 里做。** 符号、比较、排除自己，都不是线性乘加。FPGA 数字逻辑（或这里的 CPU）按 `by_check` 分组算完，再把 beta 送回阵列做 A5 / 下一轮 A2。

---

## 思路

一个校验节点连着 d 条边。对其中一条目标边 e，外信息规则还是那句：用 **其它边**，不要用自己。

精确 BP 要对其它边做 tanh 连乘。Min-Sum 把它拆成两半：

* **符号**：其它边符号相乘（+1 / −1）。等价于「其它边里负数有几个，奇数就输出负」。
* **幅度**：其它边绝对值的最小值。

实现上不给每条边都扫一遍「其它」，只扫校验节点一次：

1. 全体符号乘积 `total_sign`
2. 全体幅度的最小值、次小值，以及最小值在哪条边

目标边 e 的符号：

```text
其它边符号积  =  全体符号积  ×  自己的符号
```

因为 `sign[e] * sign[e] = 1`，乘自己一次等于除掉自己。代码里写成 `total_sign * signs[local_index]`。

目标边 e 的幅度：

* 自己不是最小 → 全体最小已经在其它边上，用 `minimum_value`
* 自己就是最小 → 其它边的最小是次小，用 `second_minimum`

把最小值那一格改成 `inf` 再 `min`，就是次小。这和「排除目标边」是同一件事，只算一次。

`sign(0)` 在 numpy 是 0，乘积会变成 0。约定 0 当正号，`signs[signs==0] = 1`，和 MATLAB `sign` 之后的修补一致。

---

## 模拟一遍

某个校验连三条边，`alpha` 为：

```text
边    e0     e1     e2
α    +3    −0.4    +1.2
```

符号：`+1, −1, +1`，全体乘积 `total_sign = −1`  
幅度：`3, 0.4, 1.2`，最小是 0.4（e1），次小是 1.2

| 目标边 | 符号 = total × 自己 | 幅度 | beta |
|---|---|---|---|
| e0 | (−1)×(+1) = − | 0.4（全体最小） | −0.4 |
| e1 | (−1)×(−1) = + | 1.2（自己是最小，用次小） | +1.2 |
| e2 | (−1)×(+1) = − | 0.4 | −0.4 |

e1 排除自己之后，剩下 +3 和 +1.2，符号积为正，最小幅度 1.2，所以 `β1 = +1.2`。  
e0、e2 排除自己之后都还含着 −0.4，符号为负，幅度 0.4。

度数 2 的校验（楼梯尾巴上常见）：两条边互为「自己 / 唯一的其它」，最小和次小就是这两条的幅度对调。

真码 13 个校验各算一遍，写出 95 个 beta。不同校验的边编号不重叠，每个 `beta[e]` 只被写一次。

---

## 完整代码（逐行）

```python
def check_node_min_sum(alpha, by_check):
    """Digital check-node Min-Sum, matching the MATLAB function."""
    alpha = np.asarray(alpha, dtype=np.float64).reshape(-1)
    if alpha.size != EDGE_COUNT:
        raise ValueError("alpha must contain %d values" % EDGE_COUNT)
    beta = np.zeros_like(alpha)
    for edges in by_check:                 # 一个校验节点上的边编号
        values = alpha[edges]
        signs = np.sign(values)
        signs[signs == 0] = 1              # 0 当 +
        total_sign = np.prod(signs)
        magnitude = np.abs(values)
        minimum_position = int(np.argmin(magnitude))
        minimum_value = float(magnitude[minimum_position])
        other = magnitude.copy()
        other[minimum_position] = np.inf
        second_minimum = float(np.min(other))
        for local_index, edge in enumerate(edges):
            selected = second_minimum if local_index == minimum_position else minimum_value
            beta[int(edge)] = total_sign * signs[local_index] * selected
    return beta
```

`reshape(-1)` 把行向量、列向量都收成一维，和 MATLAB `alpha(:).'` 对齐。

`argmin` 有并列最小值时取先出现的那个，和 MATLAB `min` 一致。

---

## 大家容易忽略的点

* **这不是 A2/A5。** 阵列只做求和。这里是符号 + 比较，必须留在数字侧。
* **排除的是当前边的 alpha，不是把校验上所有边都乘进去。** 外信息规则和 A2 排除自己是同一句话，一个发生在变量节点，一个发生在校验节点。
* **`total_sign * signs[i]` 不是「再乘一次自己当权重」。** 它是在用 ±1 除掉自己，得到其它边的符号积。
* 返回的是 **原始 beta**，还没乘 0.5。边权在矩阵里或输入上。`decode()` 里会再做 [_clip](_clip构造.md) / damping。
* `by_check` 必须是边编号。若误传成比特编号，`alpha[edges]` 取错槽，95 个数会对不齐 MATLAB。
* 幅度全相同、或只剩一条边时，次小来自 `inf` 之外的 `min`。当前楼梯最小度数是 2，不会出现空的「其它边」。

---

## 总结

```text
A2 给出 alpha[95]
    ↓
每个校验：符号积、最小、次小、排除自己
    ↓
beta[95]  （数字 Min-Sum）
    ↓
再进 A5 或下一轮 A2
```

公式就一句：

```text
beta[e] = (∏_{e'≠e} sign(α[e']))  ×  min_{e'≠e} |α[e']|
```

代码用「全体积 × 自己符号」和「最小 / 次小」把排除自己做成 O(度) 而不是 O(度²)。和 MATLAB 逐行对齐，是 FPGA 校验节点的行为级参考。
