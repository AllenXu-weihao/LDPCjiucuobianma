`timescale 1ps / 1ps
// ============================================================================
//  v4 SAIF 激励 —— post-implementation functional simulation
// ----------------------------------------------------------------------------
//  与 v3 的 sim/tb_saif_board.v 同构（保证两次 SAIF 口径可比），四处必改：
//    1) 复位等待 16 拍 → 300 拍
//       v3 只有两级同步释放；v4 新增 por_cnt，要计满 8'hFF(255) 拍 rst_all_n
//       才拉高，等不够的话消抖/解码永远复位，整个仿真白跑。
//    2) 消抖计数器 db_cnt 位宽 20 → 23，终值 1000000 → 4000000（80 ms @ 50 MHz）
//       网表里可能叫 db_cnt 也可能叫 db_cnt_reg，由 export_funcsim_v4.tcl
//       探测后写进 saif_hier_v4.vh，这里用 `ifdef 选择。
//    3) 时钟：v4 已移除 MMCM，只有 50 MHz 单域，直接 @(posedge clk_50m)。
//    4) ARM 判据改用端口 led_n[2]（= ~busy_dec），不再引用内部信号 dut.start：
//       busy_dec 恰好在 key1_fall 那一拍拉起，是「解码已接受」的端口级证据，
//       既精确对齐窗口起点，又不怕综合把内部 wire 改名（v3 曾靠 dut.start，
//       名字一旦被优化就会 xelab 报错）。
//
//  实例名必须保持 tb_saif_board_v4 / dut —— report_power_saif_v4.tcl 的
//  read_saif -strip_path {tb_saif_board_v4/dut} 依赖它。
//
//  记录窗口：busy 拉起（解码接受）→ 解码跑完 result_valid=1（led_n[0]=0）。
//  可选 +define+LONG_WINDOW 把窗口延长到覆盖 8 字节 UART 回包。
// ============================================================================
`include "saif_hier_v4.vh"

module tb_saif_board_v4;
    reg  clk_50m;
    reg  rst_n;
    reg  key1_n;
    reg  uart_rxd;
    wire uart_txd;
    wire [3:0] led_n;

    ldpc_board_top dut (
        .clk_50m (clk_50m),
        .rst_n   (rst_n),
        .key1_n  (key1_n),
        .uart_rxd(uart_rxd),
        .uart_txd(uart_txd),
        .led_n   (led_n)
    );

    // 50 MHz，周期 20 ns。funcsim 网表 timescale = 1 ps。
    initial clk_50m = 1'b0;
    always #10000 clk_50m = ~clk_50m;

    integer guard;
    initial begin
        rst_n    = 1'b0;
        key1_n   = 1'b1;
        uart_rxd = 1'b1;   // UART 空闲高（本流程只用 KEY1 触发，不喂帧）

        repeat (8) @(posedge clk_50m);
        rst_n = 1'b1;

        // ---- v4 POR：por_cnt 计满 255 拍后 rst_all_n 才拉高 ----
        repeat (300) @(posedge clk_50m);
        $display("POR_DONE t_ns=%0d", $time/1000);

        // ---- KEY1 按下（走真 KEY1 路径，不是直灌解码）----
        key1_n = 1'b0;
        repeat (8) @(posedge clk_50m);

        // ---- 跳过 80 ms 消抖：把计数器直接顶到终值 ----
`ifdef DB_CNT_IS_REG
        force dut.db_cnt_reg = 23'd4000000;
`else
        force dut.db_cnt = 23'd4000000;
`endif
        @(posedge clk_50m);
        @(negedge clk_50m);
`ifdef DB_CNT_IS_REG
        release dut.db_cnt_reg;
`else
        release dut.db_cnt;
`endif

        // ---- 等 busy 拉起：led_n[2]=~busy_dec，端口级判据，SAIF 窗口起点 ----
        guard = 0;
        while (led_n[2] !== 1'b0 && guard < 60) begin
            @(posedge clk_50m);
            guard = guard + 1;
        end
        if (led_n[2] !== 1'b0) begin
            $display("FAIL busy never asserted after %0d clk (KEY1 path / force target?)", guard);
            $finish;
        end
        $display("SAIF_ARM t_ns=%0d arm_clk=%0d led=%b", $time/1000, guard, led_n);
        $stop;   // ← run_saif_v4.tcl 在这里 open_saif

        // ---- 等解码完成：led_n[0] = ~result_valid ----
        guard = 0;
        while (led_n[0] !== 1'b0 && guard < 600) begin
            @(posedge clk_50m);
            guard = guard + 1;
        end
        if (led_n[0] !== 1'b0) begin
            $display("FAIL timeout waiting led_n[0]=0, led=%b after %0d clk", led_n, guard);
            $finish;
        end
        $display("SAIF_DONE t_ns=%0d decode_clk=%0d led=%b", $time/1000, guard, led_n);

`ifdef LONG_WINDOW
        // 可选：延长窗口覆盖 8 字节 UART 回包（8 x 10 x 434 = 34720 clk）
        repeat (36000) @(posedge clk_50m);
        $display("SAIF_DONE_LONG t_ns=%0d txd=%b", $time/1000, uart_txd);
`endif
        $finish;
    end
endmodule
