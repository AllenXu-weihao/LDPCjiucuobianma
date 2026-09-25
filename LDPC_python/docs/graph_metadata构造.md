# graph_metadata：邻接矩阵拆成边表和邻接表

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [parity_check_matrix](parity_check_matrix构造.md) · 下一篇 [construct_all_one_matrices](construct_all_one_matrices构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `graph_metadata()`。

上一篇刚把 H 填好：[parity_check_matrix构造.md](parity_check_matrix构造.md)。  
本篇接着做图论里的第二件事：**邻接矩阵 → 朴素边表 → 邻接表**。

可视化（点 H 里的 1，右边就是本函数的返回值）：[LDPC图的存储与构造.html](LDPC图的存储与构造.html)

体例对照：[leetcode-master / 图论理论基础](https://github.com/youngyangyang04/leetcode-master/blob/master/problems/kamacoder/%E5%9B%BE%E8%AE%BA%E7%90%86%E8%AE%BA%E5%9F%BA%E7%A1%80.md) 里的三种存储。

---

## 题目在问什么

手里已经有邻接矩阵 `H`（13×38）。现在要得到：

```text
bit_index[e]    边 e 连哪个比特
check_index[e]  边 e 连哪条校验
by_check[c]     校验 c 上有哪些边编号
by_bit[v]       比特 v 上有哪些边编号
```

`e` 从 0 到 94，一共 95 条边。这 95 个编号，就是后面 `beta[95]` 的下标，**顺序一旦定了就不能改**。

力扣核心代码模式会把图存好再给你。ACM 模式要自己从矩阵扫出边。本函数就是这一步。

---

## 思路

代码随想录图论里三种存储，这里一次做完：

| 存法 | 本函数里 | 干什么 |
|---|---|---|
| 邻接矩阵 | `"H"` | 上一篇刚构造的 13×38 |
| 朴素存储 | `bit_index` / `check_index` | 把每个 1 编成一条边 |
| 邻接表 | `by_check` / `by_bit` | 按点把边挂起来 |

朴素存储的好处是直观：第 e 条边就是 `(比特, 校验)` 一对。  
坏处是「这个校验连了哪些边」要全表扫一遍。所以马上再做成邻接表，Min-Sum 和 A2 才不用每次扫 95 条。

二分图要挂 **两张** 邻接表：一边按校验聚，一边按比特聚。列表里存的是 **边编号 e**，不是对面那个点。因为消息是按边走的。

---

## 模拟一遍（先用 2×3）

小 H：

```text
        b0  b1  b2
   c0    1   1   0
   c1    1   0   1
```

四个 1，四条边。

`np.nonzero(h.T)` 扫的是 **转置**。`h.T` 形状 3×2：

```text
        c0  c1
   b0    1   1
   b1    1   0
   b2    0   1
```

按行优先扫（先比特，列内再校验）：

```text
e=0  bit_index=0  check_index=0     H[0][0]
e=1  bit_index=0  check_index=1     H[1][0]
e=2  bit_index=1  check_index=0     H[0][1]
e=3  bit_index=2  check_index=1     H[1][2]
```

然后挂邻接表。`flatnonzero(check_index == 0)` 就是「check_index 里哪些位置等于 0」：

```text
by_check[0] = [0, 2]      校验0 上是边 0、2
by_check[1] = [1, 3]
by_bit[0]   = [0, 1]      比特0 上是边 0、1
by_bit[1]   = [2]
by_bit[2]   = [3]
```

Min-Sum 处理校验 0 时，拿出边 0 和边 2 的 alpha。  
A2 给边 0 算外信息时，看 `by_bit[0]`，去掉自己，剩下边 1。

校验节点那一侧的完整算法：[check_node_min_sum构造.md](check_node_min_sum构造.md)。

真码只是把 4 换成 95，扫法完全一样。

---

## 代码分四句

### 1. 先拿到 H

```python
h = parity_check_matrix()
```

邻接矩阵必须先对。H 错了，后面全错。

### 2. 扫出边表

```python
bit_index, check_index = np.nonzero(h.T)
```

`h.T` 是 38×13。`nonzero` 返回非零坐标，行优先：

```text
for v in 0..37:          # 比特，h.T 的行
    for c in 0..12:      # 校验，h.T 的列
        if H[c][v] == 1:
            记下 (bit=v, check=c)
```

所以 **先按比特列编号，同一比特上再按校验行从小到大**。

两个数组等长，按下标对齐，这就是朴素存储：

```text
e:            0    1    2   ...  94
bit_index:    v    v    v        v
check_index:  c    c    c        c
```

为什么转置再 nonzero？因为想「按列（比特）扫 H」。直接 `nonzero(h)` 会先按校验行扫，边的顺序就和 MATLAB 对不上，`beta[0]` 就不是同一条边。

### 3. 边数必须是 95

```python
if int(check_index.size) != EDGE_COUNT:
    raise RuntimeError(...)
```

H 里 1 的个数 = 边数。对不上说明上一篇楼梯或 `-1` 写错了，这里直接炸，不要带着错图往下走。

### 4. 挂两张邻接表

```python
by_check = [np.flatnonzero(check_index == c) for c in range(M)]
by_bit   = [np.flatnonzero(bit_index == v) for v in range(N)]
```

`flatnonzero(条件)` 返回「哪些下标让条件为真」。

* `check_index == 3` 为真的那些 e，就是校验 3 连着的边
* `bit_index == 7` 为真的那些 e，就是比特 7 连着的边

得到：

```text
by_check : 长度 13，每份是若干边编号
by_bit   : 长度 38，每份是若干边编号
```

这就是 `graph[s].push_back(e)`，只是用 numpy 一次性筛出来。

---

## 完整代码（逐行）

```python
def graph_metadata():
    """Construct edge ordering and check/bit adjacency lists."""
    h = parity_check_matrix()
    # 朴素边表：按比特、再按校验，给每个 1 编号
    bit_index, check_index = np.nonzero(h.T)
    if int(check_index.size) != EDGE_COUNT:
        raise RuntimeError("expected %d LDPC edges, got %d" %
                           (EDGE_COUNT, int(check_index.size)))
    # 邻接表：按点把边编号挂起来
    by_check = [np.flatnonzero(check_index == c) for c in range(M)]
    by_bit = [np.flatnonzero(bit_index == v) for v in range(N)]
    return {
        "H": h,
        "bit_index": bit_index,
        "check_index": check_index,
        "by_check": by_check,
        "by_bit": by_bit,
    }
```

---

## 大家容易忽略的点

* **扫的是 `h.T`，不是 `h`。** 换扫法，95 条边还在，但编号全变，和 MATLAB 导出的 A2 列对不上。
* **邻接表里是边编号，不是对面节点编号。** `by_check[c]` 不是「哪些比特」，是「哪些 e」。Min-Sum 要按边取 `alpha[e]`。
* **`by_bit[v]` 的顺序** 跟着边编号从小到大，因为 `flatnonzero` 按位置扫。同一比特上，校验号小的边编号也更小（由 `h.T` 的扫法保证）。
* 本函数 **不构造 A2**。A2 用 `by_bit` 找 peers，那是下一篇。
* 返回值五样一起给后面用：H 算 syndrome，边表给 beta 下标，两张表给 Min-Sum / A2 / A5。

---

## 总结

`graph_metadata` 不做译码，只换存储：

```text
邻接矩阵 H
    ↓  nonzero(h.T)
朴素边表 bit_index / check_index   长度 95
    ↓  按点筛下标
邻接表 by_check（13 份）
       by_bit   （38 份）
```

边编号 e 就是消息数组的下标。图存对了，Min-Sum 才知道一个校验上要处理哪几条边，A2 才知道「同一个比特的其它边」是谁。

打开 HTML 点一个 1，看 `e`、`bit_index[e]`、`check_index[e]`、`by_bit`、`by_check` 是否和上面这张小表同一套逻辑。下一篇：[construct_all_one_matrices构造.md](construct_all_one_matrices构造.md)，用 `by_bit` 去填 A2/A5。
