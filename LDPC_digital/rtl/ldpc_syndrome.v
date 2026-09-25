`timescale 1ns / 1ps
// Parity syndrome: nnz(H * hard_bits mod 2). MATLAB WAIT_A5.

module ldpc_syndrome (
    input  wire [37:0] hard_bits,
    output reg  [3:0]  syndrome_weight,
    output reg  [12:0] syndrome_bits
);

`include "ldpc_graph.vh"

    integer c;
    integer ones;
    reg parity;
    reg [37:0] masked;

    always @(*) begin
        ones = 0;
        syndrome_bits = 13'd0;
        for (c = 0; c < 13; c = c + 1) begin
            masked = hard_bits & ldpc_h_row(c[3:0]);
            parity = ^masked;
            syndrome_bits[c] = parity;
            if (parity)
                ones = ones + 1;
        end
        syndrome_weight = ones[3:0];
    end

endmodule
