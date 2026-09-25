`timescale 1ns / 1ps
// Parity syndrome: nnz(H * hard_bits mod 2). MATLAB WAIT_A5.
// v3.1: 展开为 13 条常数索引赋值。原循环版 `syndrome_bits[c] = parity`
// (整数 c 做位选 LHS) 在 XSim 2018.3 行为仿真中出错位选——症状:
// syndrome_bits 变成 bit0 奇偶值复制 13 份 (0 或 8191), 而 syndrome_weight
// 一直正确; 综合结果不受影响, 此写法逻辑与原版完全等价且对仿真更稳。

module ldpc_syndrome (
    input  wire [37:0] hard_bits,
    output reg  [3:0]  syndrome_weight,
    output reg  [12:0] syndrome_bits
);

`include "ldpc_graph.vh"

    always @(*) begin
        syndrome_bits[0]  = ^(hard_bits & ldpc_h_row(4'd0));
        syndrome_bits[1]  = ^(hard_bits & ldpc_h_row(4'd1));
        syndrome_bits[2]  = ^(hard_bits & ldpc_h_row(4'd2));
        syndrome_bits[3]  = ^(hard_bits & ldpc_h_row(4'd3));
        syndrome_bits[4]  = ^(hard_bits & ldpc_h_row(4'd4));
        syndrome_bits[5]  = ^(hard_bits & ldpc_h_row(4'd5));
        syndrome_bits[6]  = ^(hard_bits & ldpc_h_row(4'd6));
        syndrome_bits[7]  = ^(hard_bits & ldpc_h_row(4'd7));
        syndrome_bits[8]  = ^(hard_bits & ldpc_h_row(4'd8));
        syndrome_bits[9]  = ^(hard_bits & ldpc_h_row(4'd9));
        syndrome_bits[10] = ^(hard_bits & ldpc_h_row(4'd10));
        syndrome_bits[11] = ^(hard_bits & ldpc_h_row(4'd11));
        syndrome_bits[12] = ^(hard_bits & ldpc_h_row(4'd12));
        syndrome_weight = ({12'd0, syndrome_bits[0]}
                         + {12'd0, syndrome_bits[1]}
                         + {12'd0, syndrome_bits[2]}
                         + {12'd0, syndrome_bits[3]}
                         + {12'd0, syndrome_bits[4]}
                         + {12'd0, syndrome_bits[5]}
                         + {12'd0, syndrome_bits[6]}
                         + {12'd0, syndrome_bits[7]}
                         + {12'd0, syndrome_bits[8]}
                         + {12'd0, syndrome_bits[9]}
                         + {12'd0, syndrome_bits[10]}
                         + {12'd0, syndrome_bits[11]}
                         + {12'd0, syndrome_bits[12]});
    end

endmodule
