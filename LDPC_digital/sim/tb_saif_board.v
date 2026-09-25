`timescale 1ps / 1ps
// Gate-level stimulus for the routed netlist. Skips the 80 ms key
// debounce by forcing the counter to its terminal value, then lets the
// real KEY1 path load Lch=+2 and pulse start. SAIF is armed at start.
module tb_saif_board;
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

    // 50 MHz. Netlist timescale is 1 ps.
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
        repeat (4) @(posedge dut.clk);
        force dut.db_cnt_reg = 20'd1000000;
        @(posedge dut.clk);
        @(negedge dut.clk);
        release dut.db_cnt_reg;

        guard = 0;
        while (dut.start !== 1'b1 && guard < 40) begin
            @(posedge dut.clk);
            guard = guard + 1;
        end
        if (dut.start !== 1'b1) begin
            $display("FAIL start never rose db=%0d key_d=%b", dut.db_cnt_reg, dut.key_d_reg_n_0);
            $finish;
        end
        $display("SAIF_ARM t_ns=%0d", $time/1000);
        $stop;

        guard = 0;
        while (led_n[0] !== 1'b0 && guard < 80) begin
            @(posedge dut.clk);
            guard = guard + 1;
        end
        @(posedge dut.clk);
        if (led_n[0] !== 1'b0)
            $display("FAIL timeout led=%b", led_n);
        else
            $display("SAIF_DONE t_ns=%0d core_clks_after_start=%0d led=%b",
                     $time/1000, guard, led_n);
        $finish;
    end
endmodule
