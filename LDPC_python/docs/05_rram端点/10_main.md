# main：先准备布局，默认不写 RRAM

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [EndpointRRAMBackend](09_EndpointRRAMBackend.md)

对应代码：[ldpc_rram_endpoint.py](../../ldpc_rram_endpoint.py) 363–389 行。

---

## 题目在问什么

命令行入口。两段：

```text
永远：prepare_layout → 打印 DRY_LAYOUT_PASS
只有 --execute：program_layout → 打印 PROGRAM_COMPLETE
```

没有 `--execute` 就 `return 0`，并写明没有改 RRAM。

---

## 参数

| 参数 | 默认 | 含义 |
|---|---|---|
| `--matrix-dir` | `matrices` | 四张 CSV |
| `--layout-dir` | `prepared_endpoint_layout` | 布局输出 |
| `--chip-id` | 1 | 片子 |
| `--prog-cycle` | 480 | 写脉宽循环，必须 ≥ 1 |
| `--readback-count` | 3 | 写完读几次 |
| `--result-root` | `results/01_weight` | 写结果根目录 |
| `--execute` | 关 | 真正 `set_weight_int4` |

`prog_cycle` 和 `readback_count` 小于 1 直接 `parser.error`。

---

## 和译码的关系

`main` 不调用 `decode`，也不构造 `EndpointRRAMBackend`。它只负责把图的 0/1 连通准备好，并在明确授权时写上阵列。

译码仍是：

```text
decode(lch, matrix_dir, mode="endpoint_equivalent_cpu", array_mvm=backend)
```

0.5、Min-Sum、clip、伴随式都在 `ldpc_reference.py`。

---

## 大家容易忽略的点

* 上传代码、甚至跑 `main`，都不等于写权重。
* 桌面仓库的默认路径是相对路径。板端工作目录要对上 `matrices/`。
* `raise SystemExit(main())` 把返回码交给进程。

---

## 总结

默认是干跑布局。写阵列必须显式 `--execute`。LDPC 原理不在这个入口里重算，只在布局和以后的 MVM 回调里落地。
