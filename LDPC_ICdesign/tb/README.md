# Testbench

本目录复用 FPGA v4 的 20 帧、6 轮逐字段金标：

- `tb_frame_data.vh`：20 帧 Q4.1 输入；
- `tb_golden_xsim.csv`：每帧 6 轮 posterior/hard/syndrome；
- `tb_ldpc_v4_bitexact.v`：原 v4 核级双 pass 回归。
- `tb_ldpc_asic_top.v`：ASIC wrapper 的 37 周期、全正向量和背压保持冒烟测试。

原 TB 直接实例化 `ldpc_fpga_top`，用于证明冻结核没有在复制时改变。ASIC wrapper 的 ready/valid 随机背压 TB 是 M1 工作项，应增加以下检查：

1. input handshake 到 `out_valid` 为 37 个时钟周期；
2. `out_valid && !out_ready` 时 payload 稳定；
3. 结果消费和下一帧输入同拍时不丢帧；
4. 1000 帧连续压力测试；
5. 中途复位清空 active/out_valid。

注意：原 TB 的 `always #5` 是 100 MHz 行为仿真时钟。测试总时间不能直接标成 12.5 MHz 或 36 MHz 的物理时延。

