# EndpointRRAMBackend：阵列上做 A2/A5 那一次求和

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [program_layout](08_program_layout.md) · 下一篇 [main](10_main.md)

对应代码：[ldpc_rram_endpoint.py](../../ldpc_rram_endpoint.py) 308–360 行。

`decode(..., array_mvm=backend)` 在 endpoint 模式会调用 `array_mvm("A2"|"A5", x)`。本类就是这个回调。`main` 不创建它。

---

## 题目在问什么

输入长度 133 的 `x`（前 95 是已经乘过 0.5 的 beta，后 38 是 Lch）。输出该 stage 的向量：A2 是 95 个 alpha，A5 是 38 个 posterior。

阵列里没有整张 133 行。每一逻辑列只用压缩后的那几行，做一对差分列的乘加。

---

## 思路

对 stage 下每个 region、每一逻辑列：

```text
rows = rows_pad 里前 height 个原始行号
xb   = x[rows]，四舍五入并夹到 int8
addr = 该列这一对物理列，高度 height，宽度 2
```

SDK `calculate` 做一次正输入、一次负输入（差分抵消偏置）：

```text
dp = 正输入的（左列 ADC − 右列 ADC）
dn = 负输入的（左列 ADC − 右列 ADC）
一次样本 = (dp − dn) / 2
```

重复 `repeats` 次取平均（默认 2）。`it_time` 默认 8，是积分时间，不是译码轮数。

可选校准：`result = slope * result + intercept`，按 stage 给。没有校准就返回原始差分 ADC 域，和 CPU 的 `x @ A` 数值尺度不一定相同。

---

## 和 LDPC 的对应

压缩行号就是 A2/A5 该列的 1 所在行。

A2 的一列：Lch 那一行 + 同比特其它边的 beta 行 → alpha。  
A5 的一列：Lch + 该比特全部 beta 行 → posterior。

Min-Sum 不在这个类里。校验节点仍由 `check_node_min_sum` 在数字侧做。

---

## 大家容易忽略的点

* 列是逐列算的，不是一次把 95 列并行打完。慢，但和压缩布局一致。
* `x[rows]` 用的是原始 133 维下标。行号错了，加的就不是那条边。
* 负输入那一次是为了差分读出，不是把 LDPC 的 −1 权重写进去。
* 默认 `it_time=8`、`repeats=2`。改它们是在拧积分时间和平均次数，要单独做，不要和写脉宽绑在一次实验里。

---

## 总结

Backend 是变量节点的硬件版求和。图没变，0.5 仍在输入上，校验节点仍在外面。
