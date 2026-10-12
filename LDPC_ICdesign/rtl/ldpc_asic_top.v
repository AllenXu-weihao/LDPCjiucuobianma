`timescale 1ns / 1ps
// ASIC integration wrapper for the frozen v4 LDPC core.
// - One functional clock; core clock-enable is tied high.
// - One-entry input/output protocol with backpressure.
// - The v4 algorithm and arithmetic are unchanged.
// - This is an IP-level wrapper, not a pad/bus/DFT top.

module ldpc_asic_top #(
    parameter integer W = 6,
    parameter integer DEPLOYED = 1
) (
    input  wire                 clk,
    input  wire                 rst_n,

    input  wire                 in_valid,
    output wire                 in_ready,
    input  wire [3:0]           iterations,
    input  wire [38*W-1:0]      lch_flat,

    output reg                  out_valid,
    input  wire                 out_ready,
    output reg  [38*W-1:0]      posterior_flat,
    output reg  [37:0]          hard_bits,
    output reg  [24:0]          information_bits,
    output reg  [3:0]           syndrome_weight,
    output reg  [12:0]          syndrome_bits,

    output wire                 busy,
    output wire                 iteration_valid,
    output wire [3:0]           iteration
);

    localparam [2:0] S_DONE = 3'd5;

    reg active;

    wire core_start;
    wire core_result_valid;
    wire [38*W-1:0] core_posterior_flat;
    wire [37:0] core_hard_bits;
    wire [24:0] core_information_bits;
    wire [3:0] core_syndrome_weight;
    wire [12:0] core_syndrome_bits;
    wire [2:0] core_phase;

    // A consumed result and a new request may share an edge.  A request is
    // blocked while the core is active, so S_DONE cannot swallow a result.
    assign in_ready   = !active && (!out_valid || out_ready);
    assign core_start = in_valid && in_ready;
    assign busy       = active;

    ldpc_fpga_top #(.W(W), .DEPLOYED(DEPLOYED)) u_core (
        .clk              (clk),
        .ce               (1'b1),
        .rst_n            (rst_n),
        .start            (core_start),
        .iterations       (iterations),
        .lch_flat         (lch_flat),
        .result_valid     (core_result_valid),
        .iteration_valid  (iteration_valid),
        .iteration        (iteration),
        .posterior_flat   (core_posterior_flat),
        .hard_bits        (core_hard_bits),
        .information_bits (core_information_bits),
        .syndrome_weight  (core_syndrome_weight),
        .syndrome_bits    (core_syndrome_bits),
        .phase            (core_phase)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active           <= 1'b0;
            out_valid        <= 1'b0;
            posterior_flat   <= {38*W{1'b0}};
            hard_bits        <= 38'd0;
            information_bits <= 25'd0;
            syndrome_weight  <= 4'd0;
            syndrome_bits    <= 13'd0;
        end else begin
            if (out_valid && out_ready)
                out_valid <= 1'b0;

            if (core_start)
                active <= 1'b1;

            // The payload was written in S_WAIT_A5 on the previous edge.
            // Capturing on entry to/while in S_DONE preserves the 37-cycle
            // core latency and does not depend on result_valid being pulsed.
            if (active && (core_phase == S_DONE)) begin
                active           <= 1'b0;
                out_valid        <= 1'b1;
                posterior_flat   <= core_posterior_flat;
                hard_bits        <= core_hard_bits;
                information_bits <= core_information_bits;
                syndrome_weight  <= core_syndrome_weight;
                syndrome_bits    <= core_syndrome_bits;
            end
        end
    end

    // Keep the net visible to lint/LEC; the wrapper uses phase to avoid the
    // v4 S_DONE back-to-back-start suppression of result_valid.
    wire unused_core_result_valid = core_result_valid;

endmodule

