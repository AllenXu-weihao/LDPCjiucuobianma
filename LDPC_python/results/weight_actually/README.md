# weight_actually

阵列上 **实际读回** 的 int4 权重表。设定目标不在这里，在 `prepared_endpoint_layout/`。

每次读回新建时间戳子目录：

```text
01_target/     对照用的设定表副本
02_actual/     三次 get_weight_int4 和中位数
03_compare/    逐对差分表、summary_table.csv、report.json
```

当前判定：相对理想列差绝对值 ≤ 2（逻辑 1 列差 ≥ 13，逻辑 0 |列差| ≤ 2）。

最新实际表：`20260917_202937`（2026-09-21 重写后再读；板卡时钟未校准）。
