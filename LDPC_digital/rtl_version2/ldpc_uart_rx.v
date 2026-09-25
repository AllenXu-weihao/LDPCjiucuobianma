`timescale 1ns / 1ps
// 115200 8N1 RX. clk_hz / baud = CLKS_PER_BIT (50e6/115200 ≈ 434).

module ldpc_uart_rx #(
    parameter integer CLKS_PER_BIT = 434
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rxd,
    output reg        valid,
    output reg  [7:0] data
);

    localparam [15:0] CPB  = CLKS_PER_BIT;
    localparam [15:0] HALF = CLKS_PER_BIT / 2;

    reg [1:0] rx_sync;
    reg [1:0] state;
    reg [15:0] cnt;
    reg [2:0] bit_i;
    reg [7:0] shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_sync <= 2'b11;
        else
            rx_sync <= {rx_sync[0], rxd};
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 2'd0;
            cnt   <= 16'd0;
            bit_i <= 3'd0;
            shift <= 8'd0;
            valid <= 1'b0;
            data  <= 8'd0;
        end else begin
            valid <= 1'b0;
            case (state)
                2'd0: begin
                    if (rx_sync[1] == 1'b0) begin
                        cnt   <= 16'd0;
                        state <= 2'd1;
                    end
                end
                2'd1: begin
                    if (cnt == HALF) begin
                        if (rx_sync[1] == 1'b0) begin
                            cnt   <= 16'd0;
                            bit_i <= 3'd0;
                            state <= 2'd2;
                        end else
                            state <= 2'd0;
                    end else
                        cnt <= cnt + 16'd1;
                end
                2'd2: begin
                    if (cnt == CPB - 16'd1) begin
                        cnt   <= 16'd0;
                        shift <= {rx_sync[1], shift[7:1]};
                        if (bit_i == 3'd7)
                            state <= 2'd3;
                        else
                            bit_i <= bit_i + 3'd1;
                    end else
                        cnt <= cnt + 16'd1;
                end
                default: begin
                    if (cnt == CPB - 16'd1) begin
                        data  <= shift;
                        valid <= 1'b1;
                        state <= 2'd0;
                        cnt   <= 16'd0;
                    end else
                        cnt <= cnt + 16'd1;
                end
            endcase
        end
    end

endmodule
