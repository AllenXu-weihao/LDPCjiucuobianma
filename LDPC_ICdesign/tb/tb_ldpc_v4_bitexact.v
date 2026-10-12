`timescale 1ns / 1ps
//======================================================================
// tb_ldpc_v4_bitexact.v — rtl_version4 的双重逐位等价验证 (一次仿真跑两个 pass)
//
// 为什么是"双重":
//   pass 0: ce 每拍有效 (等效 CE_DIV=1)  —— 核心每拍推进
//            -> 与 Python Q4.1 定点金标逐位比对  ==> 证明【位宽管理】不影响结果
//   pass 1: ce 每 4 拍有效 (CE_DIV=4, 板上实际节拍)
//            -> 与 pass 0 的输出逐位比对          ==> 证明【节拍管理(ce 替代 MMCM)】
//                                                    只改时间, 不改数据
// 两个 pass 用同一个 DUT 实例, 中间复位 + 切换 ce_div, 因此只需跑一次 Vivado。
//
// 输出: xsim_results_v4.csv
//   表头: pass,frame,iter,p0..p37,hard,syn,synw
//
// 跑法 (手动, PowerShell, cwd = LDPC_digital):
//   vivado -mode batch -source fpga/create_vivado_2018.3_v4_sim.tcl
//   python sim_v4/tb_check_xsim_v4.py
//
// 采样时序: 在时钟下降沿检测 iteration_valid 的上升沿后写行 (电平中央, 无上沿竞态);
//           ce 门控时 iteration_valid 会保持 4 拍, 上升沿检测保证每迭代只写一行。
// 帧数据: 在帧尾 (每帧第 6 个 iteration_valid) 的下降沿用阻塞赋值预置下一帧,
//         距下一个 ce 采样沿 >= 0.5 拍 (CE_DIV=4 时为 3.5 拍), 无竞争。
//======================================================================
module tb_ldpc_v4_bitexact;

    localparam integer W      = 6;
    localparam integer N_ITER = 6;          // FSM 每帧固定吐 6 个 iteration_valid

`include "tb_frame_data.vh"                 // TB_N_FRAMES + tb_frame_data(f)

    localparam integer PER_PASS = TB_N_FRAMES * N_ITER;   // 每个 pass 的行数

    // ---------------- DUT ----------------
    reg              clk        = 1'b0;
    reg              rst_n      = 1'b0;
    reg              start      = 1'b0;
    reg  [3:0]       iterations = 4'd6;
    reg  [38*W-1:0]  lch_flat   = {38*W{1'b0}};

    // ---- ce 发生器: 与 rtl_version4/ldpc_board_top.v 同构 (计数器到 0 时使能) ----
    reg  [3:0]       ce_div_r   = 4'd1;     // 1 = 每拍; 4 = 每 4 拍 (模拟板上 CE_DIV=4)
    reg  [3:0]       ce_cnt     = 4'd0;
    wire             ce         = (ce_cnt == 4'd0);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            ce_cnt <= 4'd0;
        else if (ce_cnt == ce_div_r - 4'd1)
            ce_cnt <= 4'd0;
        else
            ce_cnt <= ce_cnt + 4'd1;
    end

    wire             result_valid, iteration_valid;
    wire [3:0]       iteration, syndrome_weight;
    wire [2:0]       phase;
    wire [38*W-1:0]  posterior_flat;
    wire [37:0]      hard_bits;
    wire [12:0]      syndrome_bits;

    ldpc_fpga_top #(.W(W), .DEPLOYED(1)) dut (
        .clk             (clk),
        .ce              (ce),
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

    // 100 MHz 行为仿真时钟 —— 只验证功能等价, 与时序收敛无关
    always #5 clk = ~clk;

    // ---------------- 采样与帧推进 (唯一驱动 start/lch_flat 的时序块) ----------------
    integer fd;
    integer rows_written = 0;      // 全局已写行数 = pass*PER_PASS + 本 pass 行数
    integer pass         = 0;      // 当前 pass (由主序列设置, #1 偏移, 无竞争)
    integer wr, fr, i;
    reg     iv_prev = 1'b0;

    always @(negedge clk) begin
        if (!rst_n) begin
            iv_prev = 1'b0;
            start   = 1'b0;
        end else begin
            // iteration_valid 上升沿 = 一个迭代完成, 其值此时已稳定
            if (iteration_valid && !iv_prev) begin
                wr = rows_written - pass * PER_PASS;
                if (wr < PER_PASS) begin
                    fr = wr / N_ITER;
                    $fwrite(fd, "%0d,%0d,%0d", pass, fr, iteration);
                    for (i = 0; i < 38; i = i + 1)
                        $fwrite(fd, ",%0d", $signed(posterior_flat[i*W +: W]));
                    // hard_bits[i] 就是变量 i (bit i), 与金标 hard_int 打包一致
                    $fwrite(fd, ",%0d,%0d,%0d\n",
                            hard_bits, syndrome_bits, syndrome_weight);
                    rows_written = rows_written + 1;
                    // 帧尾: 预置下一帧数据 (v4 的 S_DONE 会在下一个 ce 沿直接装载)
                    if ((wr % N_ITER) == (N_ITER - 1) && (fr + 1) < TB_N_FRAMES)
                        lch_flat = tb_frame_data(fr + 1);
                end
            end
            // start 常有效协议: 本 pass 还有帧没跑完就保持 1 (v4 已修掉丢帧缺陷)
            if (rows_written < (pass + 1) * PER_PASS)
                start = 1'b1;
            else
                start = 1'b0;
        end
        iv_prev = rst_n ? iteration_valid : 1'b0;
    end

    // ---------------- 主序列: 跑 pass0 -> 复位 -> 跑 pass1 ----------------
    integer p;
    initial begin
        fd = $fopen("xsim_results_v4.csv", "w");
        $fwrite(fd, "pass,frame,iter,posterior38,hard,syn,synw\n");

        rst_n      = 1'b0;
        start      = 1'b0;
        iterations = 4'd6;
        repeat (4) @(negedge clk);

        for (p = 0; p < 2; p = p + 1) begin
            pass        = p;
            ce_div_r    = (p == 0) ? 4'd1 : 4'd4;   // pass0: 每拍; pass1: 每 4 拍
            rst_n       = 1'b0;  #1;                // 复位 DUT + ce 计数器
            repeat (6) @(negedge clk);  #1;
            lch_flat    = tb_frame_data(0);         // 首帧数据先备好
            rst_n       = 1'b1;  #1;                // 释放复位 (#1 偏移避开同拍竞争)
            while (rows_written < (p + 1) * PER_PASS)
                @(negedge clk);                     // 等本 pass 的 120 行写完
            #1;
            $display("TB-PASS %0d done: rows=%0d ce_div=%0d",
                     p, rows_written, ce_div_r);
        end

        repeat (5) @(negedge clk);
        $fclose(fd);
        $display("TB-DONE frames=%0d passes=2 iteration_rows=%0d (expect %0d)",
                 TB_N_FRAMES, rows_written, 2 * PER_PASS);
        if (rows_written == 2 * PER_PASS)
            $display("TB-CAPTURE-OK");
        else
            $display("TB-CAPTURE-BAD");
        $finish;
    end

endmodule
