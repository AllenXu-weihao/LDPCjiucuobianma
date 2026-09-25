# prepare_layout：不碰硬件，先把布局写到磁盘

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [_validate_addr](03_validate_addr.md) · 下一篇 [load_sdk_array](05_load_sdk_array.md)

对应代码：[ldpc_rram_endpoint.py](../../ldpc_rram_endpoint.py) 114–169 行。

---

## 题目在问什么

给定 MATLAB 金标目录，生成端点布局目录。默认 `prepared_endpoint_layout/`。

这一步 **不 import SDK，不写 RRAM**。`main` 每次都会跑它；没有 `--execute` 就停在这里。

---

## 思路

1. `load_matrices` 读四张 CSV，并抠出 `edge_scale`（95 个 0.5）。
2. 只用 `A2_all_one`、`A5_all_one`。多值矩阵里的 0.5 不进阵列。
3. 每张矩阵 `compress_columns`。
4. 按 `REGION_PLAN` 切列段，`endpoint_encode_ternary`，形状必须等于地址的 `(height, width)`。
5. 写出 target、行号、列高、有效 pair 掩码，以及 `layout.json`、`edge_scale.npy`。

`layout.json` 里写明等价关系：前 95 行的 0.5 由数字侧乘 beta，RRAM 只存全 1 连通。

每个区域带 sha256，方便以后核对写进去的是不是这份 target。

---

## 模拟一遍（规模）

```text
A2 133×95 压成 3×95，再编码成 3×190，拆成 3×128 和 3×62
A5 133×38 压成 4×38，编码成 4×76，一块放下
```

三块 region，`DRY_LAYOUT_PASS regions=3`。

---

## 大家容易忽略的点

* 用的是 all_one，不是 multivalue。拿错 key，压缩阶段会因为 0.5 不是整数而失败。
* `used_pair_mask`：行号 ≥ 0 的位置才是真边。填充行不拿来算「写对率」的主指标。
* 改 H 或边编号后必须重跑本函数，旧 npy 和译码图会对不上。

---

## 总结

prepare 把「Tanner 图的 1」变成三块 int4 目标。写不写阵列，是下一步的事。
