`timescale 1ns / 1ps
// FPGA decoder FSM. MATLAB: ldpc_fpga_init.m + ldpc_fpga_step.m
// A2/A5 MVM is digital on the same FPGA (see ldpc_fpga_top + ldpc_mvm).
// DEPLOYED=1: first 95 inputs are beta>>>1, matching MATLAB edgeWeight=0.5
//             with all-one sparse adds (same as deployed y = x * A_multivalue).
// DEPLOYED=0: MATLAB baseline, no 0.5 scale.
// Version 4: registers update only when ce=1 (core cadence = clk/CE_DIV).
// S_DONE now accepts start directly (loads the next frame), fixing the v3
// issue where a start pulse in S_DONE was wasted on returning to S_IDLE,
// dropping every other back-to-back frame.

module ldpc_decoder #(
    parameter integer W = 6,
    parameter integer DEPLOYED = 1
) (
    input  wire                 clk,
    input  wire                 ce,
    input  wire                 rst_n,
    input  wire                 start,
    input  wire [3:0]           iterations,
    input  wire [38*W-1:0]      lch_flat,

    output reg                  request_valid,
    output reg                  stage_a5,
    output reg  [133*W-1:0]     mvm_input,
    input  wire                 mvm_valid,
    input  wire [95*W-1:0]      mvm_data,

    output reg                  result_valid,
    output reg                  iteration_valid,
    output reg  [3:0]           iteration,
    output reg  [38*W-1:0]      posterior_flat,
    output reg  [37:0]          hard_bits,
    output wire [24:0]          information_bits,
    output wire [3:0]           syndrome_weight,
    output wire [12:0]          syndrome_bits,
    output reg  [2:0]           phase
);

`include "ldpc_params.vh"
`include "ldpc_clip.vh"

    assign information_bits = hard_bits[24:0];

    integer i;

    reg signed [W-1:0] lch  [0:37];
    reg signed [W-1:0] beta [0:94];
    reg signed [W-1:0] post [0:37];
    reg [3:0] max_it;
    reg [3:0] it_q;

    wire [95*W-1:0] alpha_flat;
    wire [95*W-1:0] beta_raw_flat;
    wire signed [W-1:0] beta_raw [0:94];

    assign alpha_flat = mvm_data;

    genvar gi;
    generate
        for (gi = 0; gi < 95; gi = gi + 1) begin : g_ab
            assign beta_raw[gi] = beta_raw_flat[gi*W +: W];
        end
    endgenerate

    ldpc_minsum #(.W(W)) u_minsum (
        .alpha_flat (alpha_flat),
        .beta_flat  (beta_raw_flat)
    );

    ldpc_syndrome u_syn (
        .hard_bits        (hard_bits),
        .syndrome_weight  (syndrome_weight),
        .syndrome_bits    (syndrome_bits)
    );

    always @(*) begin
        for (i = 0; i < 95; i = i + 1) begin
            if (DEPLOYED != 0)
                mvm_input[i*W +: W] = beta[i] >>> 1;
            else
                mvm_input[i*W +: W] = beta[i];
        end
        for (i = 0; i < 38; i = i + 1)
            mvm_input[(95+i)*W +: W] = lch[i];
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase           <= S_IDLE;
            request_valid   <= 1'b0;
            stage_a5        <= 1'b0;
            result_valid    <= 1'b0;
            iteration_valid <= 1'b0;
            iteration       <= 4'd0;
            posterior_flat  <= {38*W{1'b0}};
            hard_bits       <= 38'd0;
            max_it          <= 4'd6;
            it_q            <= 4'd0;
            for (i = 0; i < 38; i = i + 1) begin
                lch[i]  <= {W{1'b0}};
                post[i] <= {W{1'b0}};
            end
            for (i = 0; i < 95; i = i + 1)
                beta[i] <= {W{1'b0}};
        end else if (ce) begin
            request_valid   <= 1'b0;
            iteration_valid <= 1'b0;
            case (phase)
                S_IDLE: begin
                    result_valid <= 1'b0;
                    if (start) begin
                        max_it <= (iterations == 4'd0) ? 4'd6 : iterations;
                        it_q   <= 4'd1;
                        for (i = 0; i < 38; i = i + 1)
                            lch[i] <= lch_flat[i*W +: W];
                        for (i = 0; i < 95; i = i + 1)
                            beta[i] <= {W{1'b0}};
                        phase <= S_ISSUE_A2;
                    end
                end

                S_ISSUE_A2: begin
                    stage_a5      <= 1'b0;
                    request_valid <= 1'b1;
                    phase         <= S_WAIT_A2;
                end

                S_WAIT_A2: begin
                    if (mvm_valid) begin
                        for (i = 0; i < 95; i = i + 1) begin
                            if (DEPLOYED != 0)
                                beta[i] <= ldpc_sat_mul2(ldpc_clip_msg(beta_raw[i] >>> 1));
                            else
                                beta[i] <= ldpc_clip_msg(beta_raw[i]);
                        end
                        phase <= S_ISSUE_A5;
                    end
                end

                S_ISSUE_A5: begin
                    stage_a5      <= 1'b1;
                    request_valid <= 1'b1;
                    phase         <= S_WAIT_A5;
                end

                S_WAIT_A5: begin
                    if (mvm_valid) begin
                        for (i = 0; i < 38; i = i + 1) begin
                            post[i] <= ldpc_clip_msg($signed(mvm_data[i*W +: W]));
                            posterior_flat[i*W +: W] <= ldpc_clip_msg($signed(mvm_data[i*W +: W]));
                            hard_bits[i] <= ldpc_clip_msg($signed(mvm_data[i*W +: W])) < 0;
                        end
                        iteration       <= it_q;
                        iteration_valid <= 1'b1;
                        if (it_q < max_it) begin
                            it_q  <= it_q + 4'd1;
                            phase <= S_ISSUE_A2;
                        end else
                            phase <= S_DONE;
                    end
                end

                S_DONE: begin
                    result_valid <= 1'b1;
                    if (start) begin
                        // Accept the next frame directly from S_DONE
                        // (v3 wasted a start pulse to get back to S_IDLE).
                        result_valid <= 1'b0;
                        max_it <= (iterations == 4'd0) ? 4'd6 : iterations;
                        it_q   <= 4'd1;
                        for (i = 0; i < 38; i = i + 1)
                            lch[i] <= lch_flat[i*W +: W];
                        for (i = 0; i < 95; i = i + 1)
                            beta[i] <= {W{1'b0}};
                        phase <= S_ISSUE_A2;
                    end
                end

                default: phase <= S_IDLE;
            endcase
        end
    end

endmodule
