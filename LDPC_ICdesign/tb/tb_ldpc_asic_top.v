`timescale 1ns / 1ps

module tb_ldpc_asic_top;
    localparam integer W = 6;

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg in_valid = 1'b0;
    wire in_ready;
    reg [3:0] iterations = 4'd6;
    reg [38*W-1:0] lch_flat = {38*W{1'b0}};
    wire out_valid;
    reg out_ready = 1'b0;
    wire [38*W-1:0] posterior_flat;
    wire [37:0] hard_bits;
    wire [24:0] information_bits;
    wire [3:0] syndrome_weight;
    wire [12:0] syndrome_bits;
    wire busy;
    wire iteration_valid;
    wire [3:0] iteration;

    integer i;
    integer latency_cycles;
    reg [37:0] held_hard;

    always #5 clk = ~clk;

    ldpc_asic_top #(.W(W), .DEPLOYED(1)) dut (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(in_valid),
        .in_ready(in_ready),
        .iterations(iterations),
        .lch_flat(lch_flat),
        .out_valid(out_valid),
        .out_ready(out_ready),
        .posterior_flat(posterior_flat),
        .hard_bits(hard_bits),
        .information_bits(information_bits),
        .syndrome_weight(syndrome_weight),
        .syndrome_bits(syndrome_bits),
        .busy(busy),
        .iteration_valid(iteration_valid),
        .iteration(iteration)
    );

    initial begin
        for (i = 0; i < 38; i = i + 1)
            lch_flat[i*W +: W] = 6'sd4;

        repeat (4) @(negedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        if (!in_ready) begin
            $display("FAIL: input not ready after reset");
            $finish;
        end
        in_valid = 1'b1;
        @(posedge clk); #1;
        in_valid = 1'b0;

        latency_cycles = 0;
        while (!out_valid && latency_cycles < 100) begin
            @(posedge clk); #1;
            latency_cycles = latency_cycles + 1;
        end

        if (!out_valid) begin
            $display("FAIL: result timeout");
            $finish;
        end
        if (latency_cycles != 37) begin
            $display("FAIL: latency=%0d expected=37", latency_cycles);
            $finish;
        end
        if (hard_bits != 38'd0 || syndrome_weight != 4'd0) begin
            $display("FAIL: all-positive vector hard=%0h synw=%0d", hard_bits, syndrome_weight);
            $finish;
        end

        held_hard = hard_bits;
        repeat (3) begin
            @(posedge clk); #1;
            if (!out_valid || hard_bits != held_hard) begin
                $display("FAIL: output changed under backpressure");
                $finish;
            end
        end

        @(negedge clk);
        out_ready = 1'b1;
        @(posedge clk); #1;
        out_ready = 1'b0;
        if (out_valid) begin
            $display("FAIL: out_valid did not clear after handshake");
            $finish;
        end

        $display("PASS: ASIC wrapper latency=37 cycles, all-positive decode and backpressure hold OK");
        $finish;
    end
endmodule

