# load_sdk_array：只在要写板时加载 SDK

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [prepare_layout](04_prepare_layout.md) · 下一篇 [classify_difference](06_classify_difference.md)

对应代码：[ldpc_rram_endpoint.py](../../ldpc_rram_endpoint.py) 172–181 行。

---

## 题目在问什么

板端是 PYNQ Python 3.6。SDK 里有一行调试 f-string `print(f"{weight.shape = }")`，3.6 语法不认。

本函数读 `/root/He-100_Demo/He100_sdk/sdk_array_newsystem.py`，把那一行换成 `print(weight.shape)`，再 `exec` 进一个模块，返回 `SDKArray`。

---

## 思路

不 `import He100_sdk` 直接用，是为了在加载前改掉这一行。只在 `program_layout` 里调用。dry-run 的 `main` 不会走到这里。

路径写死在板子的 Demo 目录。在 Windows 桌面仓库里跑 `--execute` 会找不到文件，这是预期：写阵列发生在板端。

---

## 大家容易忽略的点

* 这不是 LDPC。这是运行环境补丁。
* 改的是内存里的源码字符串，不改磁盘上的 SDK 文件。
* 桌面解释这份代码时不要真的去连板，除非明确要 `--execute`。

---

## 总结

SDK 入口被推迟到写权重那一刻。默认路径不碰它。
