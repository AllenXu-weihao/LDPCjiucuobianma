# decode：把零件串成固定轮数的 LDPC 译码

> [阅读顺序](00_阅读顺序与依赖.md) · 上一篇 [syndrome_weight](syndrome_weight构造.md) · 下一篇 [0.5 挪到输入](0.5从矩阵挪到输入.md) · [原理总讲 HTML](ldpc_reference讲解.html)

对应代码：[ldpc_reference.py](../ldpc_reference.py) 的 `decode()`。  
MATLAB 状态机：[ldpc_fpga_step.m](../../LDPC_matlab/LDPC/ldpc_fpga_step.m)

前面每一篇都是零件。本篇是总装，对应代码随想录里「先讲理论基础，再把模板走一遍」。

| 零件 | 题解 |
|---|---|
| H | [parity_check_matrix构造.md](parity_check_matrix构造.md) |
| 边表 / 邻接表 | [graph_metadata构造.md](graph_metadata构造.md) |
| A2 / A5 怎么打 1 | [construct_all_one_matrices构造.md](construct_all_one_matrices构造.md) |
| 读 CSV | [load_matrices构造.md](load_matrices构造.md) |
| 抠 0.5 | [recover_edge_scale构造.md](recover_edge_scale构造.md) |
| 校验金标 | [validate_matrices构造.md](validate_matrices构造.md) |
| Min-Sum | [check_node_min_sum构造.md](check_node_min_sum构造.md) |
| 饱和 | [_clip构造.md](_clip构造.md) |
| 伴随式 | [syndrome_weight构造.md](syndrome_weight构造.md) |
| 0.5 挪到输入 | [0.5从矩阵挪到输入.md](0.5从矩阵挪到输入.md) |

---

## 题目在问什么

输入 38 个信道 LLR `lch`，跑固定 `iterations` 轮（默认 6），输出：

```text
posterior[38]         每个比特的后验 LLR
hard_bits[38]         posterior < 0 判为 1
information_bits[25]  前 25 位
syndrome_weight       最后一轮还有几条校验没过
trace                 每轮的 x/alpha/beta/posterior（可选）
```

和 MATLAB FPGA 流程对齐：

```text
A2 MVM → 数字 Min-Sum → A5 MVM → 硬判决
```

RRAM 只替换两处矩阵乘。本函数默认用 numpy；`array_mvm` 不是 None 时，endpoint 路径把 A2/A5 交给后端（必须实现全 1 连通）。

**不提前停。** syndrome 掉到 0 也继续跑到设定轮数。和板上固定迭代一致。

---

## 整体流程

一轮里面发生的事：

```text
beta 寄存器（95，第一轮全 0）
        + Lch（38）
        ↓ 拼成 133
      A2  →  alpha[95]
        ↓
   Min-Sum → beta_raw[95]
        ↓  ×edge_scale，offset，clip，damping
   写回 beta 寄存器
        + Lch
        ↓ 拼成 133
      A5  →  posterior[38]
        ↓  clip，硬判决，syndrome
```

外层再循环 `iterations` 次。下一轮 A2 用的是这一轮更新后的 beta。

---

## 参数

* `lch`：长度必须 38。`>0` 更像发了 0，`<0` 更像发了 1（和硬判决 `posterior < 0` 同一套符号约定）。
* `matrix_dir`：四个 CSV 所在目录。
* `iterations`：正整数，默认 6。
* `mode`：只有两个合法值。
  * `multivalue_cpu`：0.5 在矩阵里，numpy 乘 `*_multivalue`，**不走** `array_mvm`。
  * `endpoint_equivalent_cpu`（默认）：0.5 乘在前 95 个输入上，矩阵用全 1。可以挂 RRAM。
* `control`：覆盖 `DEFAULT_CONTROL`。当前部署基本全是 1 / offset 0 / clip 50。
* `array_mvm(stage, x)`：`stage` 为 `"A2"` 或 `"A5"`，`x` 长度 133。只在 endpoint 模式生效。
* `keep_trace`：False 则 `trace` 为空列表，省内存。

---

## 进循环之前

```python
matrices = load_matrices(matrix_dir)   # 四张表 + edge_scale，内含校验
graph = graph_metadata()               # H、by_check、边编号
cfg = DEFAULT_CONTROL 再被 control 覆盖
beta_input = 全 0                       # 第一轮没有上轮校验消息
```

`learned_lch = channel_scale * lch` 每轮都算。当前 `channel_scale=1`，就是原 Lch。

---

## 一轮拆开看

### 1. 拼 A2 输入，做变量节点聚合

输入永远是 `[某系数 × beta, Lch]`，长度 133。

**multivalue：** beta 原样（再乘 `alpha_beta_scale`），乘 `A2_multivalue`（前 95 行已含 0.5）。

**endpoint：** 先 `edge_scale * beta` 再乘 `A2_all_one`。结合律保证和左边逐元素相等。有 `array_mvm` 就调用 `array_mvm("A2", x_a2)`。

得到 `alpha[95]`。

### 2. 数字 Min-Sum + 有效域整理

```python
beta_raw = check_node_min_sum(alpha, graph["by_check"])
effective_raw = edge_scale * beta_raw     # 先回到加权域
# 可选 offset：幅度减去一个正数，地板为 0（当前 offset=0，不走）
effective_raw = clip(effective_raw, 50)
# damping：和新旧有效值做凸组合（当前 damping=1，等于全用新值）
beta_input = next_effective / edge_scale  # 除回，寄存器里仍是「未乘边权」的 beta
```

为什么先乘 `edge_scale` 再 clip、再除回去？要和 MATLAB 在 **有效加权域** 做饱和、阻尼对齐。当前 w=0.5，clip 50 发生在 `0.5*betaRaw` 上，寄存器极限大约 100。见 [_clip构造.md](_clip构造.md)。

### 3. 拼 A5 输入，做后验

同样两套 mode。Lch 侧多一个 `posterior_channel_scale`（当前 1）。

```python
posterior = clip(x_a5 @ A5, 50)
hard_bits = posterior < 0
syn = syndrome_weight(H, hard_bits)
```

前 25 位才是信息位，返回值里的 `information_bits = hard_bits[:K]`。

### 4. trace

每轮存 `x_a2, alpha, beta, x_a5, posterior, syndrome_weight`。自检、画曲线、对 MATLAB 都靠这份。

---

## 两套 mode 对照

```text
multivalue_cpu
  x = [β, L]           A = A_multivalue     （0.5 在格子里）
  只用 numpy，不挂阵列

endpoint_equivalent_cpu
  x = [0.5×β, L]       A = A_all_one        （0.5 在输入上）
  numpy 或 array_mvm
```

公式：

```text
[beta, Lch] @ A_multivalue  ==  [edge_scale×beta, Lch] @ A_all_one
```

板上走右边：阵列只存 0/1 连通。见 [0.5从矩阵挪到输入.html](0.5从矩阵挪到输入.html)。

---

## DEFAULT_CONTROL（当前部署）

```text
channel_scale            1     Lch 增益
alpha_beta_scale         1     进 A2 的 beta 增益
check_offset             0     Min-Sum 后减幅度
posterior_beta_scale     1     进 A5 的 beta 增益
posterior_channel_scale  1     进 A5 的 Lch 增益
damping                  1     1=不用旧 beta
llr_clip                 50    饱和
```

全是 1 / 0 时，一轮就是：A2 → Min-Sum → ×0.5 → clip → ÷0.5 → A5 → clip → 判决。边权只在「乘 0.5 / 除 0.5」和矩阵前 95 行里出现。

---

## 返回值

```python
{
  "mode": ...,
  "iterations": 6,
  "posterior": (38,),
  "hard_bits": (38,) bool,
  "information_bits": hard_bits[:25],
  "syndrome_weight": int,      # 最后一轮
  "trace": [每轮一份, ...],
}
```

trace 里每轮也有 `syndrome_weight`，可以看到有没有往 0 掉。返回值顶层只留最后一轮。

---

## 大家容易忽略的点

* **第一轮 beta 是 0。** A2 几乎只靠 Lch。这是冷启动，不是 bug。
* **固定轮数，不按 syndrome 早停。** 板上也是固定迭代。
* **`array_mvm` 只挂 endpoint。** multivalue 路径写死 numpy 乘多值矩阵，因为阵列不打算存 0.5。
* **`beta_input` 存的是未乘边权的 beta。** 进阵列 / 进 clip 前再乘 `edge_scale`。和 MATLAB `betaInput` 同一约定。
* 硬判决符号：LLR 负才是比特 1。不要改成 `>0`。
* `information_bits` 是前 25 个硬比特，不是 25 个后验。
* 本模块不 import HE-100 SDK。真写阵列是别的脚本；这里最多通过 `array_mvm` 回调读一次 MVM。

---

## 总结

`decode` 就是 FPGA 状态机的 Python 版：

```text
读图、读 CSV、beta←0
repeat 6:
    拼 133 → A2 → alpha
    Min-Sum → 有效域 clip/damp → 写回 beta
    拼 133 → A5 → posterior → 硬判决 → syndrome
取出前 25 位
```

两种 mode 只换 0.5 放在哪，中间 Min-Sum 是同一份数字逻辑。零件篇已经把每一步拆开；本篇只负责顺序。对 MATLAB 时，比最后一轮 `posterior` / `hard_bits` / `syndrome_weight`，需要的话再对 `trace`。
