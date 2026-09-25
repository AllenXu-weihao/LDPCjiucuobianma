# readback_metrics：这块区域写得怎么样

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [classify_difference](06_classify_difference.md) · 下一篇 [program_layout](08_program_layout.md)

对应代码：[ldpc_rram_endpoint.py](../../ldpc_rram_endpoint.py) 194–234 行。

---

## 题目在问什么

给定目标 int4、读回 int4、以及哪些 pair 是真边，算出一组比率。给 `program_layout` 写进 `report.json`。

不改阵列。只比较。

---

## 思路

两层指标，不要混：

**单元级：** 每个物理 cell 是否正好等于目标 7 或 −8。`cell_exact_rate`、`cell_mae`。

**逻辑级（只统计 used pair）：** 左减右得到列差。

```text
strict：列差是否精确等于目标列差（0 或 ±15）
functional：classify_difference 是否等于目标逻辑值
uncertain：落在 99
analog within 2：|列差 − 目标列差| ≤ 2
effective weight：列差/15 与逻辑 ±1/0 的绝对误差
```

LDPC 乘法用的是列差，不是单个 cell 的电导。所以「边还在不在」看 functional / analog，cell 精确率只是写脉冲有没有打到端点。

`used_pair_mask` 为假的填充行不进这些 used 均值。把填充算进去会把 0 对 0 的容易样本算成成绩。

---

## 大家容易忽略的点

* 形状必须和 target 一致，否则直接抛。
* 阈值写进返回字典，报告里能看到当时用的 13 和 2。
* 一次读回有噪声。`program_layout` 会读多次再取 median，本函数对单次和 median 都会被调用。

---

## 总结

读回指标回答：压缩后的那些边，列差还像不像 +15 或 0。不像，变量节点求和就会加错。
