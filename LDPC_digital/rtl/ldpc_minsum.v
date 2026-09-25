`timescale 1ns / 1ps
// Digital check-node Min-Sum. MATLAB: ldpc_check_node_minsum_fpga.m
// Not mapped to RRAM. Zero LLR is treated as positive, matching sign() fixup.

module ldpc_minsum #(
    parameter integer W = 16
) (
    input  wire [95*W-1:0] alpha_flat,
    output wire [95*W-1:0] beta_flat
);

`include "ldpc_params.vh"
`include "ldpc_graph.vh"

    wire signed [W-1:0] alpha [0:94];
    reg  signed [W-1:0] beta  [0:94];

    genvar gi;
    generate
        for (gi = 0; gi < 95; gi = gi + 1) begin : g_unpack
            assign alpha[gi] = alpha_flat[gi*W +: W];
            assign beta_flat[gi*W +: W] = beta[gi];
        end
    endgenerate

    integer c, k, e;
    integer deg, min_pos;
    reg total_sign;
    reg signed [W-1:0] mag;
    reg signed [W-1:0] min_v, second_v;
    reg signed [W-1:0] aval;
    reg sgn;
    reg signed [W-1:0] abs_v;
    reg signed [W-1:0] selected;

    function signed [W-1:0] sat_abs;
        input signed [W-1:0] v;
        begin
            if (v == {1'b1, {W-1{1'b0}}})
                sat_abs = {1'b0, {W-1{1'b1}}};
            else if (v[W-1])
                sat_abs = -v;
            else
                sat_abs = v;
        end
    endfunction

    always @(*) begin
        for (e = 0; e < 95; e = e + 1)
            beta[e] = {W{1'b0}};

        for (c = 0; c < 13; c = c + 1) begin
            deg = ldpc_chk_deg(c[3:0]);
            total_sign = 1'b0; // 0 = positive product start; XOR of negatives
            min_v = {1'b0, {W-1{1'b1}}};
            second_v = {1'b0, {W-1{1'b1}}};
            min_pos = 0;

            for (k = 0; k < 8; k = k + 1) begin
                if (k < deg) begin
                    aval = alpha[ldpc_chk_edge(c[3:0], k[2:0])];
                    sgn = aval[W-1]; // 1 = negative; zero is non-negative
                    total_sign = total_sign ^ sgn;
                    abs_v = sat_abs(aval);
                    if (abs_v < min_v) begin
                        second_v = min_v;
                        min_v = abs_v;
                        min_pos = k;
                    end else if (abs_v < second_v) begin
                        second_v = abs_v;
                    end
                end
            end

            for (k = 0; k < 8; k = k + 1) begin
                if (k < deg) begin
                    e = ldpc_chk_edge(c[3:0], k[2:0]);
                    aval = alpha[e];
                    sgn = aval[W-1];
                    selected = (k == min_pos) ? second_v : min_v;
                    // exclude-self sign = total_sign XOR self sign
                    if (total_sign ^ sgn)
                        beta[e] = -selected;
                    else
                        beta[e] = selected;
                end
            end
        end
    end

endmodule
