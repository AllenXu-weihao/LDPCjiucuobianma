# Vivado 2018.3 工程（XC7A35T）

安装路径：`E:\Vivado_2018.3\Vivado\2018.3\`（`vivado.bat` 在 `bin\`）。

## 工程

- 工程：`LDPC_digital/vivado_xc7a35t/ldpc_a35t.xpr`
- 器件：`xc7a35tfgg484-1`
- 顶层：`ldpc_board_top`（AX7035 时钟/按键/LED/UART）
- 比特流：`vivado_xc7a35t/ldpc_a35t.runs/impl_1/ldpc_board_top.bit`
- 建立/编译：`fpga/run_vivado.bat`（默认 `RUN_IMPL=1`）

打开 GUI：

```bat
call E:\Vivado_2018.3\Vivado\2018.3\settings64.bat
vivado LDPC_digital\vivado_xc7a35t\ldpc_a35t.xpr
```

板上时钟 50 MHz（Y18），逻辑跑 12.5 MHz（四分频）。50 MHz 下 Min-Sum 合不拢时序；12.5 MHz 建立时间 WNS 为正。

## 上板（AX7035）

1. JTAG 下载 `ldpc_board_top.bit`
2. 按 **KEY1**：内部 LLR 全为 2.0（MATLAB 默认全零演示）
3. LED1 亮 = `result_valid`；LED2 亮 = 综合为 0（成功译全零）
4. USB 串口 115200 8N1：发 76 字节（38 个 int16 小端 Q8.8），回 `A5 + syn + 5 字节 hard + 5A`

RESET 为 F20，低有效。用户 LED 低电平点亮。
