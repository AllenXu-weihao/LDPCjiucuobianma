// Fixed (38,25) LDPC digital decoder parameters.
// Maps MATLAB ldpc_fpga_* : Q8.8 signed LLR, clip=50, scales=1, offset=0, damp=1.

`ifndef LDPC_PARAMS_VH
`define LDPC_PARAMS_VH

localparam integer LDPC_N          = 38;
localparam integer LDPC_K          = 25;
localparam integer LDPC_M          = 13;
localparam integer LDPC_E          = 95;
localparam integer LDPC_X          = 133;  // E + N
localparam integer LDPC_W          = 16;   // signed Q8.8
localparam integer LDPC_F          = 8;
localparam integer LDPC_MAX_DEG    = 8;
localparam integer LDPC_IT_W       = 4;
localparam signed  [15:0] LDPC_CLIP = 16'sd12800; // 50.0 in Q8.8

localparam [2:0] S_IDLE     = 3'd0;
localparam [2:0] S_ISSUE_A2 = 3'd1;
localparam [2:0] S_WAIT_A2  = 3'd2;
localparam [2:0] S_ISSUE_A5 = 3'd3;
localparam [2:0] S_WAIT_A5  = 3'd4;
localparam [2:0] S_DONE     = 3'd5;

`endif
