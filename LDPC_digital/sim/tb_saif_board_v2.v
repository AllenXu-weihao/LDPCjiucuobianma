`timescale 1ps / 1ps
// Version 2 gate-level stimulus. Core clock is clk_50m.
// Skips the 80 ms KEY1 debounce by forcing db_cnt to 4000000,
// then the real KEY1 path loads Lch=+2 (Q4.1 value 4) and pulses start.
// SAIF is armed at start. Instance name must stay tb_saif_board_v2/dut.
module tb_saif_board_v2;
    reg clk_50m;
    reg rst_n;
    reg key1_n;
    reg uart_rxd;
    wire uart_txd;
    wire [3:0] led_n;

    ldpc_board_top dut (
        .clk_50m(clk_50m),
        .rst_n(rst_n),
        .key1_n(key1_n),
        .uart_rxd(uart_rxd),
        .uart_txd(uart_txd),
        .led_n(led_n)
    );

    initial clk_50m = 1'b0;
    always #10000 clk_50m = ~clk_50m;

    integer guard;
    initial begin
        rst_n = 1'b0;
        key1_n = 1'b1;
        uart_rxd = 1'b1;
        repeat (8) @(posedge clk_50m);
        rst_n = 1'b1;
        repeat (16) @(posedge clk_50m);
        key1_n = 1'b0;
        repeat (4) @(posedge clk_50m);
        force dut.db_cnt_reg = 22'd4000000;
        @(posedge clk_50m);
        @(negedge clk_50m);
        release dut.db_cnt_reg;

        guard = 0;
        while (dut.start !== 1'b1 && guard < 40) begin
            @(posedge clk_50m);
            guard = guard + 1;
        end
        if (dut.start !== 1'b1) begin
            $display("FAIL start never rose");
            $finish;
        end
        $display("SAIF_ARM t_ns=%0d", $time/1000);
        $stop;

        guard = 0;
        while (led_n[0] !== 1'b0 && guard < 80) begin
            @(posedge clk_50m);
            guard = guard + 1;
        end
        @(posedge clk_50m);
        if (led_n[0] !== 1'b0)
            $display("FAIL timeout led=%b", led_n);
        else
            $display("SAIF_DONE t_ns=%0d core_clks_after_start=%0d led=%b",
                     $time/1000, guard, led_n);
        $finish;
    end
endmodule
