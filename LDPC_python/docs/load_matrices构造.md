# load_matrices：把四份 MATLAB CSV 装进一个字典

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [_load_csv](_load_csv构造.md) · 下一篇 [validate_matrices](validate_matrices构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `load_matrices()`。

上一篇 [_load_csv构造.md](_load_csv构造.md) 只负责读一个文件。  
本篇是对外入口：读四个文件、校验、再抽出 95 个边权。

导出这四个文件的 MATLAB：[export_ldpc_matrices.m](../../LDPC_matlab/LDPC/export_ldpc_matrices.m)

---

## 题目在问什么

给定目录 `matrix_dir`，返回一个字典，里面至少有：

```text
A2_all_one      133×95   全 1 连通
A5_all_one      133×38   全 1 连通
A2_multivalue   133×95   前 95 行可以是 0.5
A5_multivalue   133×38   前 95 行可以是 0.5
edge_scale      (95,)    每条边上的 0.5（从多值 / 全 1 比出来）
```

`decode()` 的两条 CPU 路径都从这里拿矩阵。目录不对、形状不对、图和代码重建的不一致，都要在进译码之前炸。

这和 ACM 模式「先读图，再检查 N、M」是同一类：输入检查放在算法前面。

---

## 思路

四步，一步都不能省：

1. 把目录收成 `Path`，后面用 `/` 拼文件名。
2. 四个文件名写死，和 MATLAB `writematrix` 对上。
3. 每个文件走 `_load_csv`。
4. `validate_matrices` 过了，再 `recover_edge_scale` 抽出 95 个 0.5。

为什么四个都要？两条等价路径各用一套：

* `multivalue_cpu` 用 `*_multivalue`，0.5 在矩阵里
* `endpoint_equivalent_cpu` 用 `*_all_one`，0.5 在输入上，系数就是 `edge_scale`

少读一个，有一条路径跑不了，自检也做不了。

---

## 模拟一遍

`matrix_dir = ".../LDPC_python/matrices"` 时，实际打开：

```text
matrices/ldpc_A2_all_one.csv
matrices/ldpc_A5_all_one.csv
matrices/ldpc_A2_multivalue.csv
matrices/ldpc_A5_multivalue.csv
```

字典推导：

```python
result = {key: _load_csv(matrix_dir / name) for key, name in names.items()}
```

等价于四次赋值。`matrix_dir / name` 是 pathlib 拼路径，Windows / Linux 都能用。

然后 `validate_matrices` 做三件事（[validate_matrices构造.md](validate_matrices构造.md)）：

* 形状必须是 133×95、133×38
* 两个 all_one 必须等于 `construct_all_one_matrices()`（边编号和 H 对得上）
* 两个 multivalue 的格子只能是 `{0, 0.5, 1}`

过了再算 `edge_scale`：见 [recover_edge_scale构造.md](recover_edge_scale构造.md)。A5 前 95 行每行只有一个 1，多值除以全 1，得到这条边的 0.5。当前码 95 个全是 0.5。

返回的字典给 `decode()` 用，不写硬盘、不碰 HE-100。

---

## 完整代码（逐行）

```python
def load_matrices(matrix_dir):
    """Load the four CSV files exported by the MATLAB folder."""
    matrix_dir = Path(matrix_dir)
    names = {
        "A2_all_one": "ldpc_A2_all_one.csv",
        "A5_all_one": "ldpc_A5_all_one.csv",
        "A2_multivalue": "ldpc_A2_multivalue.csv",
        "A5_multivalue": "ldpc_A5_multivalue.csv",
    }
    result = {key: _load_csv(matrix_dir / name)
              for key, name in names.items()}
    validate_matrices(result)
    result["edge_scale"] = recover_edge_scale(result)
    return result
```

默认目录在 `default_matrix_dir()`：本文件旁边的 `matrices/`。见 [default_matrix_dir构造.md](default_matrix_dir构造.md)。

---

## 大家容易忽略的点

* **先校验，再算 edge_scale。** 形状都错了还去做除法，报错会很难看。顺序不要对调。
* **字典的 key 没有 `.csv`。** 后面写 `matrices["A2_all_one"]`，不是文件名。
* 四个 CSV 必须是 MATLAB 那一次导出拷过来的。自己另存一份、边顺序变了，`validate_matrices` 会说和 `construct_all_one_matrices` 对不上。
* 本函数 **不构造 H**。H 在校验 all_one 时由 `construct_all_one_matrices` 现场重建，用来当金标。
* 读失败（文件不在）是 `loadtxt` 抛的，这里没有自己包一层。目录传错会在这一步暴露。

---

## 总结

```text
目录
  → 四个 CSV
  → _load_csv × 4
  → validate_matrices（形状 + 图一致 + 档位合法）
  → recover_edge_scale（95 个 0.5）
  → 字典交给 decode()
```

建图三步是「代码里怎么画这张图」。本函数是「磁盘上 MATLAB 金标是否还是那张图」。两边对上，0.5 挪到输入才有资格谈等价。
