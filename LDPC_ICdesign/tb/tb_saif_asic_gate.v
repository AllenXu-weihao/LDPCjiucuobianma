`timescale 1ns / 1ps
// Gate-level activity for the mapped NanGate netlist.
// 36 MHz, 20 frames, out_ready held so frames stream.
// Instance name tb_saif_asic_gate/dut is what read_saif strips.

module tb_saif_asic_gate;
    localparam integer W = 6;
    localparam integer N_FRAMES = 20;

`include "tb_frame_data.vh"
`include "tb_saif_expect.vh"

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg in_valid = 1'b0;
    wire in_ready;
    reg [3:0] iterations = 4'd6;
    reg [227:0] lch_flat = 228'd0;
    wire out_valid;
    reg out_ready = 1'b1;
    wire [227:0] posterior_flat;
    wire [37:0] hard_bits;
    wire [24:0] information_bits;
    wire [3:0] syndrome_weight;
    wire [12:0] syndrome_bits;
    wire busy;
    wire iteration_valid;
    wire [3:0] iteration;

    // 36 MHz: period 27.778 ns.
    always #13.889 clk = ~clk;

    ldpc_asic_top_W6_DEPLOYED1 dut (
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

    integer frame_i;
    integer guard;
    integer mismatches;
    integer saif_start_ns;

    initial begin
        mismatches = 0;
        $dumpfile("ldpc_asic_36mhz.vcd");
        $dumpvars(0, dut);
        $dumpoff;
        rst_n = 1'b0;
        in_valid = 1'b0;
        out_ready = 1'b1;
        iterations = 4'd6;
        lch_flat = tb_frame_data(0);

        repeat (8) @(negedge clk);
        rst_n = 1'b1;
        repeat (4) @(negedge clk);

        saif_start_ns = $time;
        $display("SAIF_ARM t_ns=%0d", saif_start_ns);
        $dumpon;

        for (frame_i = 0; frame_i < N_FRAMES; frame_i = frame_i + 1) begin
            guard = 0;
            while (in_ready !== 1'b1) begin
                @(negedge clk);
                guard = guard + 1;
                if (guard > 200) begin
                    $display("FAIL frame %0d: in_ready timeout", frame_i);
                    $finish;
                end
            end
            lch_flat = tb_frame_data(frame_i);
            in_valid = 1'b1;
            @(negedge clk);
            in_valid = 1'b0;

            guard = 0;
            while (out_valid !== 1'b1) begin
                @(negedge clk);
                guard = guard + 1;
                if (guard > 80) begin
                    $display("FAIL frame %0d: out_valid timeout after %0d cycles", frame_i, guard);
                    $finish;
                end
            end

            if (posterior_flat !== exp_post(frame_i) ||
                hard_bits !== exp_hard(frame_i) ||
                syndrome_bits !== exp_syn(frame_i) ||
                syndrome_weight !== exp_synw(frame_i)) begin
                mismatches = mismatches + 1;
                $display("MISMATCH frame %0d hard=%0d exp_hard=%0d synw=%0d exp_synw=%0d cycles=%0d",
                         frame_i, hard_bits, exp_hard(frame_i),
                         syndrome_weight, exp_synw(frame_i), guard);
            end else begin
                $display("FRAME %0d OK cycles=%0d", frame_i, guard);
            end
        end

        $dumpoff;
        $display("SAIF_DONE mismatches=%0d window_ns=%0d", mismatches, $time - saif_start_ns);
        if (mismatches != 0)
            $display("FAIL functional mismatch, SAIF is not usable");
        else
            $display("PASS 20 frames match golden");
        $finish;
    end
endmodule
