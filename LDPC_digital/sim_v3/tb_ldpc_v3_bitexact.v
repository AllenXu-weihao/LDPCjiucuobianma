`timescale 1ns / 1ps
//======================================================================
// tb_ldpc_v3_bitexact.v — rtl_version3 vs Python Q4.1 金标 逐位等价 XSim
//
// 数据流:
//   tb_frame_data.vh (tb_prep_xsim.py 生成, Q4.1 打包 228bit/帧)
//     -> ldpc_fpga_top (DEPLOYED=1, 6 轮 Min-Sum flooding)
//     -> 每个 iteration_valid 采样 posterior_flat / hard_bits /
//        syndrome_bits / syndrome_weight, 写入 xsim_results.csv
//
// 跑法 (手动, PowerShell, cwd = LDPC_digital):
//   vivado -mode batch -source fpga/create_vivado_2018.3_v3_sim.tcl
//   python sim_v3/tb_check_xsim.py        <- 与 tb_golden_xsim.csv 比对
//
// 判定: tb_check_xsim.py 输出 PASS <=> RTL 与 Python Q4.1 金标逐位等价
//======================================================================
module tb_ldpc_v3_bitexact;

    localparam integer W = 6;

`include "tb_frame_data.vh"   // TB_N_FRAMES + tb_frame_data(f) 帧取数函数

    // ---------------- DUT ----------------
    reg              clk        = 1'b0;
    reg              rst_n      = 1'b0;
    reg              start      = 1'b0;
    reg  [3:0]       iterations = 4'd6;
    reg  [38*W-1:0]  lch_flat   = {38*W{1'b0}};

    wire             result_valid, iteration_valid;
    wire [3:0]       iteration, syndrome_weight;
    wire [2:0]       phase;
    wire [38*W-1:0]  posterior_flat;
    wire [37:0]      hard_bits;
    wire [12:0]      syndrome_bits;

    ldpc_fpga_top #(.W(W), .DEPLOYED(1)) dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .start           (start),
        .iterations      (iterations),
        .lch_flat        (lch_flat),
        .result_valid    (result_valid),
        .iteration_valid (iteration_valid),
        .iteration       (iteration),
        .posterior_flat  (posterior_flat),
        .hard_bits       (hard_bits),
        .information_bits(),
        .syndrome_weight (syndrome_weight),
        .syndrome_bits   (syndrome_bits),
        .phase           (phase)
    );

    // 100 MHz 行为仿真时钟 —— 只验证功能等价, 与 12.5 MHz 时序收敛无关
    always #5 clk = ~clk;

    // ---------------- 帧完成脉冲 ----------------
    // 每帧固定 6 个 iteration_valid (FSM 不提前终止), 第 6 个即帧尾。
    // frame_done 为寄存器信号的组合函数, 主序列在 posedge 采样, 无竞争。
    reg [2:0] it_q_tb = 3'd0;
    wire frame_done = iteration_valid && (it_q_tb == 3'd5);

    always @(posedge clk) begin
        if (!rst_n)
            it_q_tb <= 3'd0;
        else if (iteration_valid)
            it_q_tb <= (it_q_tb == 3'd5) ? 3'd0 : it_q_tb + 3'd1;
    end

    // ---------------- 逐迭代采样 -> xsim_results.csv ----------------
    // 在时钟下降沿采样 (迭代有效电平的中央): 寄存器与组合输出均已完全
    // 稳定, 无任何上沿竞态。iteration_valid 高电平持续整个周期。
    integer fd;
    integer it_count;         // 全局迭代行计数, 只在本块内改写, 无竞争
    integer f_idx, i;

    always @(negedge clk) begin
        if (rst_n && iteration_valid) begin
            f_idx    = it_count / 6;
            it_count = it_count + 1;
            $fwrite(fd, "%0d,%0d", f_idx, iteration);
            for (i = 0; i < 38; i = i + 1)
                $fwrite(fd, ",%0d", $signed(posterior_flat[i*W +: W]));
            // hard_bits[i] 对应变量 i (bit i), 与金标 hard_int 打包一致
            $fwrite(fd, ",%0d,%0d,%0d\n", hard_bits, syndrome_bits, syndrome_weight);
        end
    end

    // ---------------- 主序列 ----------------
    // 协议: start 常有效 -> FSM DONE->IDLE->重新装载下一帧;
    //       帧边界用 frame_done (第 6 个 iteration_valid) 判定;
    //       下一帧 lch_flat 在 frame_done 后用非阻塞赋值更新,
    //       距 S_IDLE 采样沿 >= 1 拍, 确定无竞争。
    integer f;
    initial begin
        fd = $fopen("xsim_results.csv", "w");
        $fwrite(fd, "frame,iter,posterior38,hard,syn,synw\n");

        rst_n     = 1'b0;
        start     = 1'b0;
        iterations = 4'd6;
        it_count  = 0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        if (TB_N_FRAMES > 0) begin
            lch_flat = tb_frame_data(0);
            start    = 1'b1;                  // 常有效
        end

        for (f = 0; f < TB_N_FRAMES; f = f + 1) begin
            @(posedge clk);
            while (!frame_done)
                @(posedge clk);               // 等本帧第 6 个迭代
            if (f + 1 < TB_N_FRAMES)
                lch_flat <= tb_frame_data(f + 1);
            else
                start <= 1'b0;                // 最后一帧结束, 撤 start
        end

        repeat (5) @(posedge clk);
        $fclose(fd);
        $display("TB-DONE frames=%0d iteration_rows=%0d (expect %0d)",
                 TB_N_FRAMES, it_count, TB_N_FRAMES * 6);
        if (it_count == TB_N_FRAMES * 6)
            $display("TB-CAPTURE-OK");
        else
            $display("TB-CAPTURE-BAD");
        $finish;
    end

endmodule
