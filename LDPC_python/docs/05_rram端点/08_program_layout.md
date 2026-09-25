# program_layout：`--execute` 之后才写三块区域

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [readback_metrics](07_readback_metrics.md) · 下一篇 [EndpointRRAMBackend](09_EndpointRRAMBackend.md)

对应代码：[ldpc_rram_endpoint.py](../../ldpc_rram_endpoint.py) 237–305 行。

---

## 题目在问什么

把 `prepare_layout` 生成的 target 写进指定 chip，再读回、打分、存盘。

只有 `main` 看到 `--execute` 才调用。默认实验不会进这个函数。

---

## 思路

1. 读 `layout.json`，`load_sdk_array`，打开 `SDKArray(chip_id)`。
2. 建结果目录：时间戳 + `_ldpc_endpoint_program_c{脉宽}`，下面五层 `00_conditions` … `04_compare`。
3. 拷脚本和 layout，保证这次写的代码和目标可复现。
4. 每个 region：存 target → 读 before → `set_weight_int4`（`prog_cycle` 次）→ 读 `readback_count` 次 → 中位数再打分。
5. 每块写完就刷新 `report.json`。全部完成把 status 改成 complete。

写的是 int4 端点，不是 0.5。`prog_cycle` 默认 480，是写脉宽循环次数，不是译码迭代次数。

---

## 大家容易忽略的点

* 这是破坏性操作。桌面讲解不要加 `--execute`。
* 结果目录用 `exist_ok=False`，同一微秒重入会失败，避免覆盖上一次。
* 不在这里做 MVM。写完只看读回。阵列乘在 `EndpointRRAMBackend`。
* 一次一个变量：本函数把脉宽、读回次数都当成参数，不要在同一次里同时改芯片和容差还改布局。

---

## 总结

program 把三块 0/1 连通烧进 RRAM，并留下 before / 每次读回 / median。译码还没开始。
