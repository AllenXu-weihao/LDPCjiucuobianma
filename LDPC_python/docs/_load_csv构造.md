# _load_csv：把 MATLAB 导出的 CSV 读成二维矩阵

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [default_matrix_dir](default_matrix_dir构造.md) · 下一篇 [load_matrices](load_matrices构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `_load_csv()`。

前面三篇把图在内存里建好了。上板对照用的 A2/A5 不是每次现场 `construct_all_one_matrices()`，而是读 MATLAB 写好的四个 CSV。本函数就是读文件的那一层。

谁调用它：[load_matrices](../ldpc_reference.py) 读

- [ldpc_A2_all_one.csv](../matrices/ldpc_A2_all_one.csv)
- [ldpc_A5_all_one.csv](../matrices/ldpc_A5_all_one.csv)
- [ldpc_A2_multivalue.csv](../matrices/ldpc_A2_multivalue.csv)
- [ldpc_A5_multivalue.csv](../matrices/ldpc_A5_multivalue.csv)

---

## 题目在问什么

给定一个逗号分隔的 CSV 路径，返回 `float64` 的 **二维** numpy 数组。

后面 `x @ A`、`validate_matrices` 查形状 `(133, 95)` / `(133, 38)`，都默认 A 是二维的。读进来如果变成一维，形状对不上，直接炸。

这和力扣里「开数组要不要 n+1」是同一类细节：功能对，形状不对，后面全错。

---

## 思路

`np.loadtxt` 按行读数字。正常 133 行的矩阵会得到 `ndim == 2`。

但有一个坑：如果文件 **只有一行**（或者被读成一行），numpy 会把结果 **压成一维向量**，`shape` 从 `(1, n)` 变成 `(n,)`。

本仓库四个矩阵都是多行，走不到这个分支。函数仍然要防：以后有人导出一行的测试矩阵，或者文件坏了只剩一行，调用方仍然拿到二维。

`reshape(1, -1)` 的意思：固定 1 行，列数自动算。`(n,)` 变成 `(1, n)`。

最后 `asarray(..., dtype=float64)`：统一成浮点。CSV 里是 `0`、`0.5`、`1`，后面要和 `edge_scale` 做除法，不能是 int。

下划线开头 `_load_csv`：这是内部工具，不是译码 API。对外入口是 `load_matrices`。

---

## 模拟一遍

文件内容：

```text
0.5,0,1
```

`loadtxt` 得到：

```text
array([0.5, 0., 1.])     ndim=1  shape=(3,)
```

走进 `if`，reshape 之后：

```text
array([[0.5, 0., 1.]])   ndim=2  shape=(1, 3)
```

正常 A2 文件 133 行，`ndim` 已经是 2，if 不进，只转 float64。

`str(path)` 是因为传入的可能是 `pathlib.Path`。老版本 numpy 的 `loadtxt` 对 Path 不友好，先转成字符串。

---

## 完整代码（逐行）

```python
def _load_csv(path):
    value = np.loadtxt(str(path), delimiter=",")
    if value.ndim == 1:                 # 一行被压成向量
        value = value.reshape(1, -1)    # 拉回 1×n 矩阵
    return np.asarray(value, dtype=np.float64)
```

---

## 大家容易忽略的点

* **这不是建图。** 不改 H，不改边编号。只保证读进来的 A 是二维 float64。
* **`delimiter=","` 必须写。** 默认是空白分隔，MATLAB `writematrix` 写的是逗号。
* 真正核对图对不对的是后面的 `validate_matrices`：形状、是否等于 `construct_all_one_matrices()`、多值是否只含 `{0, 0.5, 1}`。本函数不检查内容。
* 一维分支对本仓库四个 CSV 是死代码，但是标准的 numpy 防护，留着是对的。

---

## 总结

```text
CSV 文件
  → loadtxt（逗号）
  → 若被压成一维，reshape 成 1×n
  → float64 二维数组
```

读完才进入 `load_matrices`：四个文件一起读、校验、再抽出边权。见 [load_matrices构造.md](load_matrices构造.md)。
