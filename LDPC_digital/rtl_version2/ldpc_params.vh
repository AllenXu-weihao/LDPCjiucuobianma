// Version 2 message format. Uniform Q4.1, inside the 5–7 bit band.
// Stored value = round(real * 2). One fraction bit keeps the 0.5 edge weight
// as an arithmetic right shift. Full scale is ±15.5 (stored -32..+31).
// MATLAB still clips at ±50 in Q8.8; the board wrapper saturates into this
// range before the value enters the decoder.
// LDPC_W_ACC is the add width for a 4-term sum. The stub has no adder, so
// this width is the saturation source, not a carry chain.

`ifndef LDPC_PARAMS_VH
`define LDPC_PARAMS_VH

localparam integer LDPC_N          = 38;
localparam integer LDPC_K          = 25;
localparam integer LDPC_M          = 13;
localparam integer LDPC_E          = 95;
localparam integer LDPC_X          = 133;  // E + N
localparam integer LDPC_W          = 6;    // signed Q4.1 message
localparam integer LDPC_W_ACC      = 8;    // message plus 2 guard bits
localparam integer LDPC_F          = 1;
localparam integer LDPC_MAX_DEG    = 8;
localparam integer LDPC_IT_W       = 4;
localparam signed  [LDPC_W-1:0] LDPC_CLIP_POS = 6'sd31;
localparam signed  [LDPC_W-1:0] LDPC_CLIP_NEG = -6'sd32;

localparam [2:0] S_IDLE     = 3'd0;
localparam [2:0] S_ISSUE_A2 = 3'd1;
localparam [2:0] S_WAIT_A2  = 3'd2;
localparam [2:0] S_ISSUE_A5 = 3'd3;
localparam [2:0] S_WAIT_A5  = 3'd4;
localparam [2:0] S_DONE     = 3'd5;

`endif
