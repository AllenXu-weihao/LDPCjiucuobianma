# _clip：对称饱和（定点饱和器的 CPU 写法）

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [Min-Sum](check_node_min_sum构造.md) · 下一篇 [syndrome_weight](syndrome_weight构造.md)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `_clip()`。  
MATLAB 金标：[ldpc_fpga_step.m](../../LDPC_matlab/LDPC/ldpc_fpga_step.m) 末尾的 `clip(value,limit)`。

上一篇刚算出原始 beta：[check_node_min_sum构造.md](check_node_min_sum构造.md)

---

## 题目在问什么

把数组里每个数限制在闭区间 `[-limit, limit]`。超出上界砍成 `limit`，超出下界砍成 `-limit`，中间不动。

默认 `limit = 50`，来自 `DEFAULT_CONTROL["llr_clip"]`，对应部署包里的 `ldpcLlrClip`。

这不是图，不是 Min-Sum。这是动态范围保护：LLR 被 Min-Sum 放大之后，不能无限涨，否则定点溢出、DAC/ADC 窗口也塞不下。

MATLAB 注释写明：定点实现时对应饱和器。

---

## 思路

对称夹逼，两层：

```text
先 max(value, -limit)   把小于 -limit 的抬上来
再 min(...,  limit)     把大于  limit 的压下去
```

numpy 的 `minimum` / `maximum` 是逐元素的，数组、标量都能用。`float(limit)` 避免传入 numpy 标量或 int 时类型别扭。

下划线开头：内部工具。真正的阈值在 `control["llr_clip"]`，不写死在函数里。

---

## 模拟一遍

`limit = 50`

```text
  3  →   3
 50  →  50
 80  →  50
-50  → -50
-80  → -50
```

`decode()` 里用了两次：

1. Min-Sum 之后、乘上 `edge_scale` 的有效域：`effective_raw = _clip(..., llr_clip)`
2. A5 算出的后验：`posterior = _clip(..., llr_clip)`

当前部署 `offset=0`、`damping=1`、边权 0.5。clip 发生在 `0.5 * betaRaw` 上，再除回 0.5 存进 `betaInput`。所以 beta 寄存器侧的极限大约是 `50 / 0.5 = 100`，不是 50。Verilog 必须 clip **同一个域**，不能只把 `betaRaw` 砍到 50 就当金标。

---

## 完整代码（逐行）

```python
def _clip(value, limit):
    return np.minimum(np.maximum(value, -float(limit)), float(limit))
```

MATLAB：

```matlab
value = min(max(value, -limit), limit);
```

逐元素语义相同。

---

## 大家容易忽略的点

* **这不是 0.5 边权。** 0.5 是图上的边缩放；clip 是饱和。一个在乘，一个在砍。
* **对称。** 没有偏置，正负同样远。`offset` 才是减幅度，当前部署是 0。
* 两次调用共用同一个 `llr_clip`。改控制字典会同时影响 beta 有效域和 posterior。
* `limit <= 0` 没有单独检查。传 0 会把所有值变成 0；传负数区间是空的，结果会烂。部署包给的是 50。
* 硬判决用的是 `posterior < 0`，clip 不改变符号（非零时），只砍幅度。已经是 0 的仍是 0。

---

## 总结

```text
x  →  max(x, -L)  →  min(..., L)  →  落在 [-L, L]
```

Min-Sum 和 A5 之后各做一次。对应 FPGA 饱和器，默认 L=50。clip 的是有效加权域，不是随手砍原始 beta。
