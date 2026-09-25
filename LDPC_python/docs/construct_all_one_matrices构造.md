# construct_all_one_matrices：用邻接表填 A2 / A5

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [graph_metadata](graph_metadata构造.md) · 下一篇 [读金标 default_matrix_dir](default_matrix_dir构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `construct_all_one_matrices()`。

前两篇：

1. [parity_check_matrix构造.md](parity_check_matrix构造.md) 写出邻接矩阵 H
2. [graph_metadata构造.md](graph_metadata构造.md) 拆成边表和 `by_bit`

本篇第三步：同一张 Tanner 图，两种加法，填出全 1 的 A2、A5。

可视化：[LDPC图的存储与构造.html](LDPC图的存储与构造.html) 点一条边，右边「A2 第 e 列打哪些 1」就是本函数在干什么。

---

## 题目在问什么

已经知道每条边属于哪个比特（`bit_index`），每个比特上有哪些边（`by_bit`）。现在要两张 **稀疏全 1** 矩阵：

```text
A2 : 133 × 95     给每条边算 alpha（变量节点外信息）
A5 : 133 × 38     给每个比特算 posterior（后验）
```

133 = 95 条边的 beta + 38 个比特的 Lch。  
输入约定写死：

```text
x[0 .. 94]      beta，按边编号 e
x[95 .. 132]    Lch，按比特编号 v      也就是 x[95 + v]
y = x @ A        行向量乘矩阵
```

A 的第 `j` 列，就是输出 `y[j]` 该把输入的哪些分量加起来。格子里只打 0 或 1，所以叫 `all_one`。0.5 是后话，本函数不碰。

---

## 思路

这不是另画一张图。H 还是那张二分图。A2/A5 描述的是：**沿变量节点把哪些消息加在一起**。

变量节点上，一个比特连着若干条边，再加上自己的信道 Lch。

两种加法差在「要不要加当前边自己」：

* **A2 外信息**：给边 `e` 送去校验节点的 alpha，**不能包含边 e 自己的 beta**（否则自己传自己）。加的是：同比特其它边的 beta + 这个比特的 Lch。
* **A5 后验**：给比特 `v` 做判决，**要把这个比特上所有边都加上**，再加 Lch。

大家可以把它想成树上 DFS：走儿子的时候不要走回父亲（A2 排除自己）；最后报总账的时候儿子全算（A5 不排除）。

本函数只按比特聚合，所以只用 `bit_index` 和 `by_bit`，用不到 `by_check`。`by_check` 是给数字 Min-Sum 的，不进阵列。

---

## 模拟一遍（还用 2×3）

小图四条边、三个比特：

```text
e0=(b0,c0)  e1=(b0,c1)  e2=(b1,c0)  e3=(b2,c1)
by_bit[0] = [0, 1]
by_bit[1] = [2]
by_bit[2] = [3]
```

输入 x 长度 = 4+3 = 7：

```text
x = [β0, β1, β2, β3,  L0, L1, L2]
     行0   1   2   3   行4  5   6
```

**A2 第 0 列**（给边 e0 算 alpha）：边 e0 属于比特 0，peers = `{1}`（去掉自己）

```text
打 1 的行：行 1（β1）和 行 4（L0，因为 4 = EDGE_COUNT + 0）
alpha[0] = β1 + L0
```

**A2 第 1 列**：属于比特 0，peers = `{0}`

```text
alpha[1] = β0 + L0
```

度数为 1 的比特（b1 只有边 e2）：peers 是空的，A2 那一列只打 Lch 一行。`alpha[2] = L1`。

**A5 第 0 列**（给比特 0 算后验）：所有边 0、1 都加，再加上 L0

```text
posterior[0] = β0 + β1 + L0
```

对比一下边 e0：

```text
A2:  α0 =     β1 + L0     排除自己
A5:  p0 = β0 + β1 + L0     不排除
```

真码只是 4 换成 95、3 换成 38。

---

## 代码分两段

### A2：按边填列，排除自己

```python
a2 = np.zeros((EDGE_COUNT + N, EDGE_COUNT), dtype=np.float64)
#     133 行                 95 列
for target in range(EDGE_COUNT):
    bit = int(bit_index[target])
    peers = by_bit[bit][by_bit[bit] != target]
    a2[EDGE_COUNT + bit, target] = 1.0   # Lch 行
    a2[peers, target] = 1.0              # 其它边的 beta 行
```

`target` 就是列号 e。  
`bit_index[e]` 告诉你这条边属于哪个变量节点。  
`by_bit[bit] != target` 把当前边从邻接表里抠掉，剩下的才是 peers。

两处打 1：

```text
行 95 + bit     ←  这个比特的 Lch
行 peers[i]     ←  同一比特其它边的 beta
```

所以：

```text
alpha[e] = Lch[bit] + sum(同一比特上 e'≠e 的 beta[e'])
```

### A5：按比特填列，全部加上

```python
a5 = np.zeros((EDGE_COUNT + N, N), dtype=np.float64)
#     133 行              38 列
for bit in range(N):
    a5[EDGE_COUNT + bit, bit] = 1.0      # 自己的 Lch
    a5[by_bit[bit], bit] = 1.0           # 这个比特上所有边
```

列号就是比特号。这次 **没有** `!= target`。

```text
posterior[v] = Lch[v] + sum(比特 v 上所有 beta)
```

numpy 可以一次给一列的多个行赋值：`a5[by_bit[bit], bit] = 1.0`，`by_bit[bit]` 是一串边编号，正好当行下标。

---

## 完整代码（逐行）

```python
def construct_all_one_matrices():
    """Construct the expected sparse A2 and A5 connectivity matrices."""
    graph = graph_metadata()
    bit_index = graph["bit_index"]
    by_bit = graph["by_bit"]

    a2 = np.zeros((EDGE_COUNT + N, EDGE_COUNT), dtype=np.float64)
    for target in range(EDGE_COUNT):
        bit = int(bit_index[target])
        peers = by_bit[bit][by_bit[bit] != target]   # 排除自己
        a2[EDGE_COUNT + bit, target] = 1.0
        a2[peers, target] = 1.0

    a5 = np.zeros((EDGE_COUNT + N, N), dtype=np.float64)
    for bit in range(N):
        a5[EDGE_COUNT + bit, bit] = 1.0
        a5[by_bit[bit], bit] = 1.0                   # 不排除
    return a2, a5
```

---

## 大家容易忽略的点

* **A2 排除自己，A5 不排除。** 两段 for 看起来像复制粘贴，差就差在 `!= target`。搞反了，外信息和后验就反了。
* **行 95+v 才是 Lch，行 v 是 beta。** 比特 0 的信道不是第 0 行，是第 95 行。写 `a2[bit, e]` 就连错输入。
* **A2 的列是边，A5 的列是比特。** 形状 133×95 和 133×38，列的含义不同，不要都按 e 去填 A5。
* **用不到 `by_check`。** 校验节点的聚合是数字 Min-Sum，不是这两张阵列。
* **这里的 1 不是 H 的 1 再抄一遍。** H 描述谁和谁相连；A2/A5 描述加哪些输入。H 是 13×38，A2 是 133×95。
* `validate_matrices` 会拿本函数的结果去对 MATLAB 导出的 `A2_all_one.csv`。CSV 怎么读进来见 [_load_csv构造.md](_load_csv构造.md)。对不上就是边编号顺序或 peers 排除写错。
* 0.5 不在这里。多值矩阵只是把前 95 行的 1 改成 0.5，图结构一个点都没改。见 [0.5从矩阵挪到输入.md](0.5从矩阵挪到输入.md)。

---

## 总结

三步建图到这里收官：

```text
H 13×38                     谁和谁相连
    ↓
边表 + by_bit                边怎么编号、比特上有哪些边
    ↓
A2 133×95  排除自己 → alpha
A5 133×38  全部加上 → posterior
```

背这一对公式就够：

```text
alpha[e]      = Lch[bit(e)] + sum(同比特其它边的 beta)
posterior[v]  = Lch[v]      + sum(比特 v 全部 beta)
```

打开 HTML 点一条边，核对：peers 行 + `95+bit` 行是 1，自己那一行在 A2 上必须是 0。
