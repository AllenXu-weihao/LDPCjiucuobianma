`timescale 1ns / 1ps
// Version 2 stand-in for ldpc_mvm. Same handshake, no adders.
// One cycle after request_valid, mvm_valid rises.
// A2 returns 0, so Min-Sum writes beta = 0.
// A5 copies the 38 channel LLRs from mvm_input into the first 38 lanes.
// With beta = 0 that posterior equals the channel. The +2 demo still
// finishes with hard bits 0 and syndrome 0. Later-iteration correction
// is not reproduced.
module ldpc_mvm_stub #(
    parameter integer W = 6
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             request_valid,
    input  wire             stage_a5,
    input  wire [133*W-1:0] mvm_input,
    output reg              mvm_valid,
    output reg  [95*W-1:0]  mvm_data
);
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mvm_valid <= 1'b0;
            mvm_data  <= {95*W{1'b0}};
        end else begin
            mvm_valid <= request_valid;
            mvm_data <= {95*W{1'b0}};
            if (request_valid && stage_a5) begin
                for (i = 0; i < 38; i = i + 1)
                    mvm_data[i*W +: W] <= mvm_input[(95+i)*W +: W];
            end
        end
    end
endmodule
