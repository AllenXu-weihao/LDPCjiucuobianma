`timescale 1ns / 1ps
// 115200 8N1 TX.

module ldpc_uart_tx #(
    parameter integer CLKS_PER_BIT = 434
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,
    input  wire [7:0] data,
    output reg        busy,
    output reg        txd
);

    localparam [15:0] CPB = CLKS_PER_BIT;
    reg [3:0] bit_i;
    reg [15:0] cnt;
    reg [9:0] shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy  <= 1'b0;
            txd   <= 1'b1;
            bit_i <= 4'd0;
            cnt   <= 16'd0;
            shift <= 10'h3ff;
        end else if (!busy) begin
            if (start) begin
                shift <= {1'b1, data, 1'b0};
                busy  <= 1'b1;
                bit_i <= 4'd0;
                cnt   <= 16'd0;
                txd   <= 1'b0;
            end
        end else if (cnt == CPB - 16'd1) begin
            cnt <= 16'd0;
            if (bit_i == 4'd9) begin
                busy <= 1'b0;
                txd  <= 1'b1;
            end else begin
                bit_i <= bit_i + 4'd1;
                txd   <= shift[1];
                shift <= {1'b1, shift[9:1]};
            end
        end else
            cnt <= cnt + 16'd1;
    end

endmodule
