// Digital FPGA sparse MVM. MATLAB gold: y = x * A (all-one A2/A5).
// Connectivity is wired adders, not RRAM. 0.5 edge weight is a
// right-shift on the first 95 inputs in ldpc_decoder (DEPLOYED=1).
// Version 3: W=6, acc 8-bit (2 guard bits), output SATURATES to
// +31/-32 instead of truncating. Truncation wraps when terms exceed W-bit.
// Version 4: registers update only when ce=1 (core cadence = clk/CE_DIV).
`timescale 1ns / 1ps
module ldpc_mvm #(
    parameter integer W = 6
) (
    input  wire             clk,
    input  wire             ce,
    input  wire             rst_n,
    input  wire             request_valid,
    input  wire             stage_a5,
    input  wire [133*W-1:0] mvm_input,
    output reg              mvm_valid,
    output reg  [95*W-1:0]  mvm_data
);
    integer i;
    localparam integer ACC_W = W + 2;
    reg signed [W-1:0] x [0:132];
    reg signed [ACC_W-1:0] acc;
    reg req_q;
    reg stage_q;
    localparam signed [ACC_W-1:0] SAT_MAX = 8'sd31;
    localparam signed [ACC_W-1:0] SAT_MIN = -8'sd32;
    function signed [W-1:0] sat_clip;
        input signed [ACC_W-1:0] v;
        begin
            if (v > SAT_MAX)
                sat_clip = SAT_MAX[W-1:0];
            else if (v < SAT_MIN)
                sat_clip = SAT_MIN[W-1:0];
            else
                sat_clip = v[W-1:0];
        end
    endfunction
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            req_q <= 1'b0;
            stage_q <= 1'b0;
            for (i = 0; i < 133; i = i + 1)
                x[i] <= {W{1'b0}};
        end else if (ce) begin
            req_q <= request_valid;
            if (request_valid) begin
                stage_q <= stage_a5;
                for (i = 0; i < 133; i = i + 1)
                    x[i] <= mvm_input[i*W +: W];
            end
        end
    end
    always @(*) begin
        mvm_valid = req_q;
        mvm_data  = {95*W{1'b0}};
        if (req_q && !stage_q) begin
            acc = $signed(x[1]) + $signed(x[2]) + $signed(x[95]);
            mvm_data[0*W +: W] = sat_clip(acc);
            acc = $signed(x[0]) + $signed(x[2]) + $signed(x[95]);
            mvm_data[1*W +: W] = sat_clip(acc);
            acc = $signed(x[0]) + $signed(x[1]) + $signed(x[95]);
            mvm_data[2*W +: W] = sat_clip(acc);
            acc = $signed(x[4]) + $signed(x[5]) + $signed(x[96]);
            mvm_data[3*W +: W] = sat_clip(acc);
            acc = $signed(x[3]) + $signed(x[5]) + $signed(x[96]);
            mvm_data[4*W +: W] = sat_clip(acc);
            acc = $signed(x[3]) + $signed(x[4]) + $signed(x[96]);
            mvm_data[5*W +: W] = sat_clip(acc);
            acc = $signed(x[7]) + $signed(x[8]) + $signed(x[97]);
            mvm_data[6*W +: W] = sat_clip(acc);
            acc = $signed(x[6]) + $signed(x[8]) + $signed(x[97]);
            mvm_data[7*W +: W] = sat_clip(acc);
            acc = $signed(x[6]) + $signed(x[7]) + $signed(x[97]);
            mvm_data[8*W +: W] = sat_clip(acc);
            acc = $signed(x[10]) + $signed(x[11]) + $signed(x[98]);
            mvm_data[9*W +: W] = sat_clip(acc);
            acc = $signed(x[9]) + $signed(x[11]) + $signed(x[98]);
            mvm_data[10*W +: W] = sat_clip(acc);
            acc = $signed(x[9]) + $signed(x[10]) + $signed(x[98]);
            mvm_data[11*W +: W] = sat_clip(acc);
            acc = $signed(x[13]) + $signed(x[14]) + $signed(x[99]);
            mvm_data[12*W +: W] = sat_clip(acc);
            acc = $signed(x[12]) + $signed(x[14]) + $signed(x[99]);
            mvm_data[13*W +: W] = sat_clip(acc);
            acc = $signed(x[12]) + $signed(x[13]) + $signed(x[99]);
            mvm_data[14*W +: W] = sat_clip(acc);
            acc = $signed(x[16]) + $signed(x[17]) + $signed(x[100]);
            mvm_data[15*W +: W] = sat_clip(acc);
            acc = $signed(x[15]) + $signed(x[17]) + $signed(x[100]);
            mvm_data[16*W +: W] = sat_clip(acc);
            acc = $signed(x[15]) + $signed(x[16]) + $signed(x[100]);
            mvm_data[17*W +: W] = sat_clip(acc);
            acc = $signed(x[19]) + $signed(x[20]) + $signed(x[101]);
            mvm_data[18*W +: W] = sat_clip(acc);
            acc = $signed(x[18]) + $signed(x[20]) + $signed(x[101]);
            mvm_data[19*W +: W] = sat_clip(acc);
            acc = $signed(x[18]) + $signed(x[19]) + $signed(x[101]);
            mvm_data[20*W +: W] = sat_clip(acc);
            acc = $signed(x[22]) + $signed(x[23]) + $signed(x[102]);
            mvm_data[21*W +: W] = sat_clip(acc);
            acc = $signed(x[21]) + $signed(x[23]) + $signed(x[102]);
            mvm_data[22*W +: W] = sat_clip(acc);
            acc = $signed(x[21]) + $signed(x[22]) + $signed(x[102]);
            mvm_data[23*W +: W] = sat_clip(acc);
            acc = $signed(x[25]) + $signed(x[26]) + $signed(x[103]);
            mvm_data[24*W +: W] = sat_clip(acc);
            acc = $signed(x[24]) + $signed(x[26]) + $signed(x[103]);
            mvm_data[25*W +: W] = sat_clip(acc);
            acc = $signed(x[24]) + $signed(x[25]) + $signed(x[103]);
            mvm_data[26*W +: W] = sat_clip(acc);
            acc = $signed(x[28]) + $signed(x[29]) + $signed(x[104]);
            mvm_data[27*W +: W] = sat_clip(acc);
            acc = $signed(x[27]) + $signed(x[29]) + $signed(x[104]);
            mvm_data[28*W +: W] = sat_clip(acc);
            acc = $signed(x[27]) + $signed(x[28]) + $signed(x[104]);
            mvm_data[29*W +: W] = sat_clip(acc);
            acc = $signed(x[31]) + $signed(x[32]) + $signed(x[105]);
            mvm_data[30*W +: W] = sat_clip(acc);
            acc = $signed(x[30]) + $signed(x[32]) + $signed(x[105]);
            mvm_data[31*W +: W] = sat_clip(acc);
            acc = $signed(x[30]) + $signed(x[31]) + $signed(x[105]);
            mvm_data[32*W +: W] = sat_clip(acc);
            acc = $signed(x[34]) + $signed(x[35]) + $signed(x[106]);
            mvm_data[33*W +: W] = sat_clip(acc);
            acc = $signed(x[33]) + $signed(x[35]) + $signed(x[106]);
            mvm_data[34*W +: W] = sat_clip(acc);
            acc = $signed(x[33]) + $signed(x[34]) + $signed(x[106]);
            mvm_data[35*W +: W] = sat_clip(acc);
            acc = $signed(x[37]) + $signed(x[38]) + $signed(x[107]);
            mvm_data[36*W +: W] = sat_clip(acc);
            acc = $signed(x[36]) + $signed(x[38]) + $signed(x[107]);
            mvm_data[37*W +: W] = sat_clip(acc);
            acc = $signed(x[36]) + $signed(x[37]) + $signed(x[107]);
            mvm_data[38*W +: W] = sat_clip(acc);
            acc = $signed(x[40]) + $signed(x[41]) + $signed(x[108]);
            mvm_data[39*W +: W] = sat_clip(acc);
            acc = $signed(x[39]) + $signed(x[41]) + $signed(x[108]);
            mvm_data[40*W +: W] = sat_clip(acc);
            acc = $signed(x[39]) + $signed(x[40]) + $signed(x[108]);
            mvm_data[41*W +: W] = sat_clip(acc);
            acc = $signed(x[43]) + $signed(x[44]) + $signed(x[109]);
            mvm_data[42*W +: W] = sat_clip(acc);
            acc = $signed(x[42]) + $signed(x[44]) + $signed(x[109]);
            mvm_data[43*W +: W] = sat_clip(acc);
            acc = $signed(x[42]) + $signed(x[43]) + $signed(x[109]);
            mvm_data[44*W +: W] = sat_clip(acc);
            acc = $signed(x[46]) + $signed(x[47]) + $signed(x[110]);
            mvm_data[45*W +: W] = sat_clip(acc);
            acc = $signed(x[45]) + $signed(x[47]) + $signed(x[110]);
            mvm_data[46*W +: W] = sat_clip(acc);
            acc = $signed(x[45]) + $signed(x[46]) + $signed(x[110]);
            mvm_data[47*W +: W] = sat_clip(acc);
            acc = $signed(x[49]) + $signed(x[50]) + $signed(x[111]);
            mvm_data[48*W +: W] = sat_clip(acc);
            acc = $signed(x[48]) + $signed(x[50]) + $signed(x[111]);
            mvm_data[49*W +: W] = sat_clip(acc);
            acc = $signed(x[48]) + $signed(x[49]) + $signed(x[111]);
            mvm_data[50*W +: W] = sat_clip(acc);
            acc = $signed(x[52]) + $signed(x[53]) + $signed(x[112]);
            mvm_data[51*W +: W] = sat_clip(acc);
            acc = $signed(x[51]) + $signed(x[53]) + $signed(x[112]);
            mvm_data[52*W +: W] = sat_clip(acc);
            acc = $signed(x[51]) + $signed(x[52]) + $signed(x[112]);
            mvm_data[53*W +: W] = sat_clip(acc);
            acc = $signed(x[55]) + $signed(x[56]) + $signed(x[113]);
            mvm_data[54*W +: W] = sat_clip(acc);
            acc = $signed(x[54]) + $signed(x[56]) + $signed(x[113]);
            mvm_data[55*W +: W] = sat_clip(acc);
            acc = $signed(x[54]) + $signed(x[55]) + $signed(x[113]);
            mvm_data[56*W +: W] = sat_clip(acc);
            acc = $signed(x[58]) + $signed(x[59]) + $signed(x[114]);
            mvm_data[57*W +: W] = sat_clip(acc);
            acc = $signed(x[57]) + $signed(x[59]) + $signed(x[114]);
            mvm_data[58*W +: W] = sat_clip(acc);
            acc = $signed(x[57]) + $signed(x[58]) + $signed(x[114]);
            mvm_data[59*W +: W] = sat_clip(acc);
            acc = $signed(x[61]) + $signed(x[115]);
            mvm_data[60*W +: W] = sat_clip(acc);
            acc = $signed(x[60]) + $signed(x[115]);
            mvm_data[61*W +: W] = sat_clip(acc);
            acc = $signed(x[63]) + $signed(x[116]);
            mvm_data[62*W +: W] = sat_clip(acc);
            acc = $signed(x[62]) + $signed(x[116]);
            mvm_data[63*W +: W] = sat_clip(acc);
            acc = $signed(x[65]) + $signed(x[117]);
            mvm_data[64*W +: W] = sat_clip(acc);
            acc = $signed(x[64]) + $signed(x[117]);
            mvm_data[65*W +: W] = sat_clip(acc);
            acc = $signed(x[67]) + $signed(x[118]);
            mvm_data[66*W +: W] = sat_clip(acc);
            acc = $signed(x[66]) + $signed(x[118]);
            mvm_data[67*W +: W] = sat_clip(acc);
            acc = $signed(x[69]) + $signed(x[119]);
            mvm_data[68*W +: W] = sat_clip(acc);
            acc = $signed(x[68]) + $signed(x[119]);
            mvm_data[69*W +: W] = sat_clip(acc);
            acc = $signed(x[71]) + $signed(x[120]);
            mvm_data[70*W +: W] = sat_clip(acc);
            acc = $signed(x[70]) + $signed(x[120]);
            mvm_data[71*W +: W] = sat_clip(acc);
            acc = $signed(x[73]) + $signed(x[121]);
            mvm_data[72*W +: W] = sat_clip(acc);
            acc = $signed(x[72]) + $signed(x[121]);
            mvm_data[73*W +: W] = sat_clip(acc);
            acc = $signed(x[75]) + $signed(x[122]);
            mvm_data[74*W +: W] = sat_clip(acc);
            acc = $signed(x[74]) + $signed(x[122]);
            mvm_data[75*W +: W] = sat_clip(acc);
            acc = $signed(x[77]) + $signed(x[123]);
            mvm_data[76*W +: W] = sat_clip(acc);
            acc = $signed(x[76]) + $signed(x[123]);
            mvm_data[77*W +: W] = sat_clip(acc);
            acc = $signed(x[79]) + $signed(x[124]);
            mvm_data[78*W +: W] = sat_clip(acc);
            acc = $signed(x[78]) + $signed(x[124]);
            mvm_data[79*W +: W] = sat_clip(acc);
            acc = $signed(x[81]) + $signed(x[125]);
            mvm_data[80*W +: W] = sat_clip(acc);
            acc = $signed(x[80]) + $signed(x[125]);
            mvm_data[81*W +: W] = sat_clip(acc);
            acc = $signed(x[83]) + $signed(x[126]);
            mvm_data[82*W +: W] = sat_clip(acc);
            acc = $signed(x[82]) + $signed(x[126]);
            mvm_data[83*W +: W] = sat_clip(acc);
            acc = $signed(x[85]) + $signed(x[127]);
            mvm_data[84*W +: W] = sat_clip(acc);
            acc = $signed(x[84]) + $signed(x[127]);
            mvm_data[85*W +: W] = sat_clip(acc);
            acc = $signed(x[87]) + $signed(x[128]);
            mvm_data[86*W +: W] = sat_clip(acc);
            acc = $signed(x[86]) + $signed(x[128]);
            mvm_data[87*W +: W] = sat_clip(acc);
            acc = $signed(x[89]) + $signed(x[129]);
            mvm_data[88*W +: W] = sat_clip(acc);
            acc = $signed(x[88]) + $signed(x[129]);
            mvm_data[89*W +: W] = sat_clip(acc);
            acc = $signed(x[91]) + $signed(x[130]);
            mvm_data[90*W +: W] = sat_clip(acc);
            acc = $signed(x[90]) + $signed(x[130]);
            mvm_data[91*W +: W] = sat_clip(acc);
            acc = $signed(x[93]) + $signed(x[131]);
            mvm_data[92*W +: W] = sat_clip(acc);
            acc = $signed(x[92]) + $signed(x[131]);
            mvm_data[93*W +: W] = sat_clip(acc);
            acc = $signed(x[132]);
            mvm_data[94*W +: W] = sat_clip(acc);
        end else if (req_q && stage_q) begin
            acc = $signed(x[0]) + $signed(x[1]) + $signed(x[2]) + $signed(x[95]);
            mvm_data[0*W +: W] = sat_clip(acc);
            acc = $signed(x[3]) + $signed(x[4]) + $signed(x[5]) + $signed(x[96]);
            mvm_data[1*W +: W] = sat_clip(acc);
            acc = $signed(x[6]) + $signed(x[7]) + $signed(x[8]) + $signed(x[97]);
            mvm_data[2*W +: W] = sat_clip(acc);
            acc = $signed(x[9]) + $signed(x[10]) + $signed(x[11]) + $signed(x[98]);
            mvm_data[3*W +: W] = sat_clip(acc);
            acc = $signed(x[12]) + $signed(x[13]) + $signed(x[14]) + $signed(x[99]);
            mvm_data[4*W +: W] = sat_clip(acc);
            acc = $signed(x[15]) + $signed(x[16]) + $signed(x[17]) + $signed(x[100]);
            mvm_data[5*W +: W] = sat_clip(acc);
            acc = $signed(x[18]) + $signed(x[19]) + $signed(x[20]) + $signed(x[101]);
            mvm_data[6*W +: W] = sat_clip(acc);
            acc = $signed(x[21]) + $signed(x[22]) + $signed(x[23]) + $signed(x[102]);
            mvm_data[7*W +: W] = sat_clip(acc);
            acc = $signed(x[24]) + $signed(x[25]) + $signed(x[26]) + $signed(x[103]);
            mvm_data[8*W +: W] = sat_clip(acc);
            acc = $signed(x[27]) + $signed(x[28]) + $signed(x[29]) + $signed(x[104]);
            mvm_data[9*W +: W] = sat_clip(acc);
            acc = $signed(x[30]) + $signed(x[31]) + $signed(x[32]) + $signed(x[105]);
            mvm_data[10*W +: W] = sat_clip(acc);
            acc = $signed(x[33]) + $signed(x[34]) + $signed(x[35]) + $signed(x[106]);
            mvm_data[11*W +: W] = sat_clip(acc);
            acc = $signed(x[36]) + $signed(x[37]) + $signed(x[38]) + $signed(x[107]);
            mvm_data[12*W +: W] = sat_clip(acc);
            acc = $signed(x[39]) + $signed(x[40]) + $signed(x[41]) + $signed(x[108]);
            mvm_data[13*W +: W] = sat_clip(acc);
            acc = $signed(x[42]) + $signed(x[43]) + $signed(x[44]) + $signed(x[109]);
            mvm_data[14*W +: W] = sat_clip(acc);
            acc = $signed(x[45]) + $signed(x[46]) + $signed(x[47]) + $signed(x[110]);
            mvm_data[15*W +: W] = sat_clip(acc);
            acc = $signed(x[48]) + $signed(x[49]) + $signed(x[50]) + $signed(x[111]);
            mvm_data[16*W +: W] = sat_clip(acc);
            acc = $signed(x[51]) + $signed(x[52]) + $signed(x[53]) + $signed(x[112]);
            mvm_data[17*W +: W] = sat_clip(acc);
            acc = $signed(x[54]) + $signed(x[55]) + $signed(x[56]) + $signed(x[113]);
            mvm_data[18*W +: W] = sat_clip(acc);
            acc = $signed(x[57]) + $signed(x[58]) + $signed(x[59]) + $signed(x[114]);
            mvm_data[19*W +: W] = sat_clip(acc);
            acc = $signed(x[60]) + $signed(x[61]) + $signed(x[115]);
            mvm_data[20*W +: W] = sat_clip(acc);
            acc = $signed(x[62]) + $signed(x[63]) + $signed(x[116]);
            mvm_data[21*W +: W] = sat_clip(acc);
            acc = $signed(x[64]) + $signed(x[65]) + $signed(x[117]);
            mvm_data[22*W +: W] = sat_clip(acc);
            acc = $signed(x[66]) + $signed(x[67]) + $signed(x[118]);
            mvm_data[23*W +: W] = sat_clip(acc);
            acc = $signed(x[68]) + $signed(x[69]) + $signed(x[119]);
            mvm_data[24*W +: W] = sat_clip(acc);
            acc = $signed(x[70]) + $signed(x[71]) + $signed(x[120]);
            mvm_data[25*W +: W] = sat_clip(acc);
            acc = $signed(x[72]) + $signed(x[73]) + $signed(x[121]);
            mvm_data[26*W +: W] = sat_clip(acc);
            acc = $signed(x[74]) + $signed(x[75]) + $signed(x[122]);
            mvm_data[27*W +: W] = sat_clip(acc);
            acc = $signed(x[76]) + $signed(x[77]) + $signed(x[123]);
            mvm_data[28*W +: W] = sat_clip(acc);
            acc = $signed(x[78]) + $signed(x[79]) + $signed(x[124]);
            mvm_data[29*W +: W] = sat_clip(acc);
            acc = $signed(x[80]) + $signed(x[81]) + $signed(x[125]);
            mvm_data[30*W +: W] = sat_clip(acc);
            acc = $signed(x[82]) + $signed(x[83]) + $signed(x[126]);
            mvm_data[31*W +: W] = sat_clip(acc);
            acc = $signed(x[84]) + $signed(x[85]) + $signed(x[127]);
            mvm_data[32*W +: W] = sat_clip(acc);
            acc = $signed(x[86]) + $signed(x[87]) + $signed(x[128]);
            mvm_data[33*W +: W] = sat_clip(acc);
            acc = $signed(x[88]) + $signed(x[89]) + $signed(x[129]);
            mvm_data[34*W +: W] = sat_clip(acc);
            acc = $signed(x[90]) + $signed(x[91]) + $signed(x[130]);
            mvm_data[35*W +: W] = sat_clip(acc);
            acc = $signed(x[92]) + $signed(x[93]) + $signed(x[131]);
            mvm_data[36*W +: W] = sat_clip(acc);
            acc = $signed(x[94]) + $signed(x[132]);
            mvm_data[37*W +: W] = sat_clip(acc);
        end
    end
endmodule

