`timescale 1ns / 1ps
// Fixed-point clip. MATLAB clip(v, llrClip=50) in Q8.8.

`ifndef LDPC_CLIP_VH
`define LDPC_CLIP_VH

function automatic signed [15:0] ldpc_clip16;
    input signed [15:0] v;
    begin
        if (v > 16'sd12800)
            ldpc_clip16 = 16'sd12800;
        else if (v < -16'sd12800)
            ldpc_clip16 = -16'sd12800;
        else
            ldpc_clip16 = v;
    end
endfunction

// Saturating arithmetic *2 (restore MATLAB betaInput = effective / 0.5).
function automatic signed [15:0] ldpc_sat_mul2;
    input signed [15:0] v;
    begin
        if (v > 16'sd16383)
            ldpc_sat_mul2 = 16'sh7fff;
        else if (v < -16'sd16384)
            ldpc_sat_mul2 = 16'sh8000;
        else
            ldpc_sat_mul2 = v <<< 1;
    end
endfunction

`endif
