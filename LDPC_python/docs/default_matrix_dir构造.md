# default_matrix_dir：默认去本文件旁边的 matrices/

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [construct_all_one_matrices](construct_all_one_matrices构造.md) · 下一篇 [_load_csv](_load_csv构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 最后一行辅助函数。  
谁用这四个 CSV：[load_matrices构造.md](load_matrices构造.md)  
总装：[decode构造.md](decode构造.md)

---

## 题目在问什么

不传目录的时候，四个 MATLAB CSV 在哪？

返回一个 `Path`：`ldpc_reference.py` 所在目录下的 `matrices/`。

本仓库就是：

```text
LDPC_python/ldpc_reference.py
LDPC_python/matrices/ldpc_A2_all_one.csv
...
```

这不是算法。这是路径约定：金标矩阵跟参考实现放在一起，不依赖从哪个工作目录启动 Python。

---

## 思路

`__file__` 是当前这份 `.py` 的路径，可能是相对路径。

```text
Path(__file__)          可能是 ldpc_reference.py
  .resolve()            变成绝对路径，解开 .. 和符号链接
  .parent               去掉文件名，得到 LDPC_python/
  / "matrices"          拼上子目录
```

`/` 是 pathlib 拼接，Windows、Linux 都能用，不要自己写 `"\\"`。

为什么不用 `os.getcwd()`？`cd` 到别处再跑脚本，当前工作目录就不是 `LDPC_python/`，会找不到 CSV。跟源码走才稳。

---

## 模拟一遍

假设文件在：

```text
C:\Users\123\Desktop\LDPCjiucuobianma\LDPC_python\ldpc_reference.py
```

```text
parent  = ...\LDPC_python
返回值  = ...\LDPC_python\matrices
```

`decode(lch, default_matrix_dir())` 就会读这个文件夹里的四个 CSV。

MATLAB 原件在 [LDPC_matlab/LDPC/matrices/](../../LDPC_matlab/LDPC/matrices/)。Python 对照用的是拷过来的副本。本函数不会指到 MATLAB 目录。

---

## 完整代码（逐行）

```python
def default_matrix_dir():
    return Path(__file__).resolve().parent / "matrices"
```

`ldpc_reference.py` 到此结束。没有更多隐藏逻辑。

---

## 大家容易忽略的点

* **这不是 `load_matrices`。** 只给路径，不读文件、不校验。目录不存在要等到 `loadtxt` 才报错。
* 打包成 zip、用 `exec` 跑没有 `__file__` 的环境会挂。本项目是普通脚本，没这个问题。
* 改金标请改 `LDPC_python/matrices/` 这份副本，或改完 MATLAB 再拷过来。
* `decode` 的第二个参数必须自己传目录。本函数只是默认值的来源，没有在 `decode` 里写死。调用方可以指向别的文件夹做对照。

---

## 总结

```text
ldpc_reference.py 所在目录 / matrices
```

参考实现和金标 CSV 绑定在一起。`ldpc_reference.py` 的函数清单到这里收官。
