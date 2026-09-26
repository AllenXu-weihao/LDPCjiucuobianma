`timescale 1ns / 1ps
// Version 4. Decoder flow is unchanged. Data path is 6-bit Q4.1 and the
// A2/A5 sparse adders (ldpc_mvm, saturated W=6 version) are back on-chip,
// unlike the version 2 stub. Same request/valid handshake.
// Version 4 adds `ce` (clock enable): all core registers update only on
// cycles where ce=1, so the core cadence is clk/CE_DIV without a PLL.

module ldpc_fpga_top #(
    parameter integer W = 6,
    parameter integer DEPLOYED = 1
) (
    input  wire                 clk,
    input  wire                 ce,
    input  wire                 rst_n,
    input  wire                 start,
    input  wire [3:0]           iterations,
    input  wire [38*W-1:0]      lch_flat,
    output wire                 result_valid,
    output wire                 iteration_valid,
    output wire [3:0]           iteration,
    output wire [38*W-1:0]      posterior_flat,
    output wire [37:0]          hard_bits,
    output wire [24:0]          information_bits,
    output wire [3:0]           syndrome_weight,
    output wire [12:0]          syndrome_bits,
    output wire [2:0]           phase
);

    wire request_valid;
    wire stage_a5;
    wire [133*W-1:0] mvm_input;
    wire mvm_valid;
    wire [95*W-1:0] mvm_data;

    ldpc_decoder #(.W(W), .DEPLOYED(DEPLOYED)) u_dec (
        .clk(clk),
        .ce(ce),
        .rst_n(rst_n),
        .start(start),
        .iterations(iterations),
        .lch_flat(lch_flat),
        .request_valid(request_valid),
        .stage_a5(stage_a5),
        .mvm_input(mvm_input),
        .mvm_valid(mvm_valid),
        .mvm_data(mvm_data),
        .result_valid(result_valid),
        .iteration_valid(iteration_valid),
        .iteration(iteration),
        .posterior_flat(posterior_flat),
        .hard_bits(hard_bits),
        .information_bits(information_bits),
        .syndrome_weight(syndrome_weight),
        .syndrome_bits(syndrome_bits),
        .phase(phase)
    );

    ldpc_mvm #(.W(W)) u_mvm (
        .clk(clk),
        .ce(ce),
        .rst_n(rst_n),
        .request_valid(request_valid),
        .stage_a5(stage_a5),
        .mvm_input(mvm_input),
        .mvm_valid(mvm_valid),
        .mvm_data(mvm_data)
    );

endmodule
