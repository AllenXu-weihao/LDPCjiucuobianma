# LDPC 纯 FPGA 数字译码器

忆阻器 / HE-100 是另一条线。本目录把 MATLAB 金标 **整段译码** 做成 FPGA 数字逻辑：A2、A5 也是片上稀疏加，**不接 RRAM**。

## 器件（已选定）

**XC7A35T-1FGG484C**（Vivado：`xc7a35tfgg484-1`），常见板 AX7035。  
Vivado 2018.3：`E:\Vivado_2018.3\Vivado\2018.3\bin\vivado.bat`

工程与比特流见 `fpga/README.md`、`vivado_xc7a35t/ldpc_a35t.xpr`。  
**跑完的综合/时序/资源报告：** [`FPGA综合实现报告.md`](FPGA综合实现报告.md)。

纯 FPGA，不接忆阻器。A2/A5 在片上做稀疏加。

综合顶层（核）：`rtl/ldpc_fpga_top.v`  
板级顶层：`rtl/ldpc_board_top.v`（UART/KEY 灌 38 个 LLR，不能把 608 bit 拉到管脚）。

## 和 MATLAB 的对应

| MATLAB 金标 | FPGA |
|-------------|------|
| `ldpc_fpga_step` | `ldpc_decoder.v` |
| `ldpc_check_node_minsum_fpga` | `ldpc_minsum.v` |
| `y = x * A`（A2/A5） | `ldpc_mvm.v` 稀疏加法器 |
| `H * bits mod 2` | `ldpc_syndrome.v` |

`DEPLOYED=1`（默认）：边权 0.5 用算术右移，A2/A5 用全 1 连接做加法，与 MATLAB `deployed` 的 `y=x*A_multivalue` 结合律等价。

## 上板端口（只需这些）

| 信号 | 方向 |
|------|------|
| `clk`, `rst_n` | in |
| `start` | in，脉冲锁存 38 个 Q8.8 LLR |
| `iterations` | in，0 视为 6 |
| `lch_flat` | in，38×16 |
| `result_valid` | out |
| `hard_bits` / `information_bits` | out，38 bit / 低 25 位 |
| `posterior_flat`, `syndrome_weight` | out |

内部 `request_valid` 只连到片上 `ldpc_mvm`，不引出芯片。

## 文件

```text
rtl/ldpc_fpga_top.v   综合顶层
rtl/ldpc_decoder.v    状态机 + Min-Sum + 判决
rtl/ldpc_mvm.v        数字 A2/A5（脚本生成）
rtl/ldpc_minsum.v
rtl/ldpc_syndrome.v
rtl/ldpc_graph.vh
rtl/ldpc_params.vh
rtl/ldpc_clip.vh
```

Vivado：建工程，加 `rtl/*.v` 与 `rtl/*.vh`，顶层 `ldpc_fpga_top`，约束时钟和你的 LLR/结果接口。还没有现成的引脚 xdc，接到你们自己的 UART/BRAM/测试激励即可。

仿真（需 Icarus）：

```bat
sim_iverilog.bat
```

金标仍是 MATLAB `run_ldpc_fpga_example('deployed',6,Lch)`。FPGA 路径未综合、未过板级时序前，不能说已经在器件上跑通。
