# validate_matrices：金标 CSV 必须还是那张图

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [load_matrices](load_matrices构造.md) · 下一篇 [recover_edge_scale](recover_edge_scale构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `validate_matrices()`。

[load_matrices](load_matrices构造.md) 读完四个 CSV 立刻调用本函数，过了才允许 `recover_edge_scale`。  
现场重建图的金标：[construct_all_one_matrices构造.md](construct_all_one_matrices构造.md)

---

## 题目在问什么

手里有四张从磁盘读进来的矩阵。要确认三件事，有一件不对就抛 `ValueError`，不让 `decode()` 用错图去译码。

```text
1. 形状     133×95 / 133×38
2. 连通性   all_one 必须等于代码现场重建的 A2/A5
3. 档位     multivalue 的格子只能是 {0, 0.5, 1}
```

这和刷题时「读完 N、M 先 assert，再开邻接表」是同一类：输入检查放在算法前面。错图乘得再准也是错的。

文档字符串写了 *row-scale relation*，边权比值的细查在下一函数 `recover_edge_scale`。本函数只保证「能比」：形状对、图对、档位合法。

---

## 思路

三道闸，由浅入深。

**第一闸：形状。**  
连 133、95、38 都对不上，后面 `x @ A` 维度直接炸。四个矩阵 **两两同尺寸**：all_one 和 multivalue 只是格子里的数不同，端口必须一样，才能在同一套地址上切换。

**第二闸：连通性。**  
`construct_all_one_matrices()` 用当前仓库的 H、边编号、`by_bit` 现场打一遍 1。磁盘上的 `A2_all_one` / `A5_all_one` 必须 **逐元素相等**。

这是在查：MATLAB 导出时用的边顺序，和 Python 的 `np.nonzero(h.T)` 是不是同一套。差一个边编号，`beta[0]` 就不是同一条边。

只用 all_one 去对。multivalue 前 95 行是 0.5，和全 1 金标本来就不相等。

**第三闸：档位。**  
多值矩阵允许的非结构值只有 0.5 和 1（加上结构上的 0）。出现 0.7、2、负数，就不是当前冻结的边权，endpoint 那条「输入乘 0.5」也不再严格等价。

`np.isin(矩阵, [0, 0.5, 1]).all()`：每个格子都在这个集合里。

---

## 模拟一遍

假设有人把 A2 CSV 存成了 133×94（少一列）：

```text
第一闸：A2_all_one shape (133, 94) != (133, 95)  → 抛错
```

形状对，但 MATLAB 用另一种顺序扫边，第 0 列 peers 和 Python 不一致：

```text
第二闸：array_equal 为 False
→ "A2_all_one does not match the reconstructed LDPC graph"
```

形状、连通都对，但有人把某个 0.5 改成了 0.6：

```text
第三闸：0.6 不在 {0, 0.5, 1}  → 抛错
```

三闸全过：这四张表可以拿去抠 `edge_scale`，再进 `decode()`。

---

## 完整代码（逐行）

```python
def validate_matrices(matrices):
    """Verify dimensions, graph connectivity and the row-scale relation."""
    expected_shapes = {
        "A2_all_one": (133, 95),
        "A5_all_one": (133, 38),
        "A2_multivalue": (133, 95),
        "A5_multivalue": (133, 38),
    }
    for name, shape in expected_shapes.items():
        if tuple(matrices[name].shape) != shape:
            raise ValueError("%s shape %s != %s" %
                             (name, matrices[name].shape, shape))

    expected_a2, expected_a5 = construct_all_one_matrices()
    if not np.array_equal(matrices["A2_all_one"], expected_a2):
        raise ValueError("A2_all_one does not match the reconstructed LDPC graph")
    if not np.array_equal(matrices["A5_all_one"], expected_a5):
        raise ValueError("A5_all_one does not match the reconstructed LDPC graph")

    allowed = np.array([0.0, 0.5, 1.0])
    for name in ("A2_multivalue", "A5_multivalue"):
        if not np.isin(matrices[name], allowed).all():
            raise ValueError("%s contains levels outside {0, 0.5, 1}" % name)
```

`tuple(...)` 是因为 numpy 的 `.shape` 是 tuple 也行，有时读进来是别的序列类型，先收成 tuple 再比。

`array_equal` 要求值和形状都一样，不接受「差不多」。all_one 必须是精确的 0/1。

---

## 大家容易忽略的点

* **不检查 multivalue 是否等于「all_one 前 95 行乘 0.5」。** 那个比值交给 `recover_edge_scale`。本函数只锁档位集合。
* **不重建 H 去和 CSV 比 H。** 比对的是 A2/A5。H 在 `construct_all_one_matrices` 内部用，外层看不到。
* 四个名字必须都在字典里。缺 key 是 `KeyError`，不是本函数的 `ValueError`。
* 浮点 0.5 必须就是 0.5。CSV 写成 `0.5000001` 会卡在第三闸。当前 MATLAB `writematrix` 写的就是干净的 0.5。
* 本函数 **没有返回值**。通过就沉默，失败就抛。`load_matrices` 靠「没炸」往下走。

---

## 总结

三道闸：

```text
形状 133×95 / 133×38
    ↓
all_one == 代码现场重建的连通图
    ↓
multivalue 格子 ∈ {0, 0.5, 1}
    ↓
才允许抠 edge_scale、才允许 decode
```

这是 MATLAB 金标和 Python 图之间的合同。合同破了，后面谈 0.5 挪到输入没有意义。
