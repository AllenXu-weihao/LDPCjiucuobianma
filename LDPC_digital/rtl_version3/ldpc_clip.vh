`timescale 1ns / 1ps
// Saturate an 8-bit sum back to the 6-bit Q4.1 message. Truncation is not used.

`ifndef LDPC_CLIP_VH
`define LDPC_CLIP_VH

function automatic signed [5:0] ldpc_clip_msg;
    input signed [7:0] v;
    begin
        if (v > 8'sd31)
            ldpc_clip_msg = 6'sd31;
        else if (v < -8'sd32)
            ldpc_clip_msg = -6'sd32;
        else
            ldpc_clip_msg = v[5:0];
    end
endfunction

// *2 in a 7-bit intermediate, then saturate to Q4.1.
// Restores MATLAB betaInput = effective / 0.5 after the >>>1.
function automatic signed [5:0] ldpc_sat_mul2;
    input signed [5:0] v;
    reg signed [6:0] doubled;
    begin
        doubled = {v[5], v} <<< 1;
        if (doubled > 7'sd31)
            ldpc_sat_mul2 = 6'sd31;
        else if (doubled < -7'sd32)
            ldpc_sat_mul2 = -6'sd32;
        else
            ldpc_sat_mul2 = doubled[5:0];
    end
endfunction

// Host frame is still int16 Q8.8. Round to Q4.1 and saturate.
// +2.0 (512) maps to stored 4. ±50 maps to ±31 / -32.
function automatic signed [5:0] ldpc_q88_to_q41;
    input signed [15:0] v;
    reg signed [16:0] mag;
    reg signed [16:0] q;
    begin
        if (v >= 0)
            q = ({v[15], v} + 17'sd64) >>> 7;
        else begin
            mag = -{v[15], v};
            q = -((mag + 17'sd64) >>> 7);
        end
        if (q > 17'sd31)
            ldpc_q88_to_q41 = 6'sd31;
        else if (q < -17'sd32)
            ldpc_q88_to_q41 = -6'sd32;
        else
            ldpc_q88_to_q41 = q[5:0];
    end
endfunction

`endif
