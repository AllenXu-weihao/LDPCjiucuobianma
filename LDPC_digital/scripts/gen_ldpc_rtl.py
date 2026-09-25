#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Emit frozen LDPC graph ROM and FPGA digital sparse MVM (y = x * A)."""
from __future__ import print_function

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PY = Path(__file__).resolve().parents[2] / "LDPC_python"
sys.path.insert(0, str(PY))

from ldpc_reference import (  # noqa: E402
    EDGE_COUNT, M, N, K, construct_all_one_matrices, graph_metadata,
)


def h_row_verilog(row):
    """38-bit literal, LSB = variable 0."""
    msb_first = "".join(str(int(b)) for b in row[::-1])
    return "38'b%s" % msb_first


def write_graph_vh(path, graph):
    lines = []
    lines.append("// Auto-generated. Do not edit.")
    lines.append("// Source: LDPC_python.graph_metadata() / parity_check_matrix().")
    lines.append("// Included per-module; no include-guard (Vivado 2018.3).")
    lines.append("")
    deg = [int(len(e)) for e in graph["by_check"]]
    lines.append("// Check-node degree. Index 0 .. 12.")
    lines.append("function [3:0] ldpc_chk_deg;")
    lines.append("    input [3:0] chk;")
    lines.append("    begin")
    lines.append("        case (chk)")
    for c, d in enumerate(deg):
        lines.append("            4'd%d: ldpc_chk_deg = 4'd%d;" % (c, d))
    lines.append("            default: ldpc_chk_deg = 4'd0;")
    lines.append("        endcase")
    lines.append("    end")
    lines.append("endfunction")
    lines.append("")
    lines.append("// Local slot k of check c -> global edge 0..94.")
    lines.append("function [6:0] ldpc_chk_edge;")
    lines.append("    input [3:0] chk;")
    lines.append("    input [2:0] slot;")
    lines.append("    begin")
    lines.append("        case ({chk, slot})")
    for c, edges in enumerate(graph["by_check"]):
        for k, e in enumerate(edges):
            lines.append("            {4'd%d, 3'd%d}: ldpc_chk_edge = 7'd%d;" % (c, k, int(e)))
    lines.append("            default: ldpc_chk_edge = 7'd0;")
    lines.append("        endcase")
    lines.append("    end")
    lines.append("endfunction")
    lines.append("")
    lines.append("// H row, bit j = variable j (LSB = v0).")
    lines.append("function [37:0] ldpc_h_row;")
    lines.append("    input [3:0] chk;")
    lines.append("    begin")
    lines.append("        case (chk)")
    for c in range(M):
        lines.append("            4'd%d: ldpc_h_row = %s;" % (c, h_row_verilog(graph["H"][c])))
    lines.append("            default: ldpc_h_row = 38'd0;")
    lines.append("        endcase")
    lines.append("    end")
    lines.append("endfunction")
    lines.append("")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_mvm_fpga(path, a2, a5, w=16, acc_extra=5, sat_out=False):
    """acc_extra: guard bits above W for the sum (v1=5, v3=2 for 4-term sums).
    sat_out: saturate output to W-bit signed range instead of truncating
    acc[W-1:0] (v1 truncation silently wraps once W < 16)."""
    acc_w = w + acc_extra
    lines = []
    lines.append("// Digital FPGA sparse MVM. MATLAB gold: y = x * A (all-one A2/A5).")
    lines.append("// Connectivity is wired adders, not RRAM. 0.5 edge weight is a")
    lines.append("// right-shift on the first 95 inputs in ldpc_decoder (DEPLOYED=1).")
    if sat_out:
        lines.append("// Version 3: W=%d, acc %d-bit (%d guard bits), output SATURATES to" % (w, acc_w, acc_extra))
        lines.append("// +%d/-%d instead of truncating. Truncation wraps when terms exceed W-bit." % (2**(w-1) - 1, 2**(w-1)))
    lines.append("`timescale 1ns / 1ps")
    lines.append("module ldpc_mvm #(")
    lines.append("    parameter integer W = %d" % w)
    lines.append(") (")
    lines.append("    input  wire             clk,")
    lines.append("    input  wire             rst_n,")
    lines.append("    input  wire             request_valid,")
    lines.append("    input  wire             stage_a5,")
    lines.append("    input  wire [133*W-1:0] mvm_input,")
    lines.append("    output reg              mvm_valid,")
    lines.append("    output reg  [95*W-1:0]  mvm_data")
    lines.append(");")
    lines.append("    integer i;")
    lines.append("    localparam integer ACC_W = W + %d;" % acc_extra)
    lines.append("    reg signed [W-1:0] x [0:132];")
    lines.append("    reg signed [ACC_W-1:0] acc;")
    lines.append("    reg req_q;")
    lines.append("    reg stage_q;")
    if sat_out:
        lines.append("    localparam signed [ACC_W-1:0] SAT_MAX = %(acc)d'sd%(max)d;" % {"acc": acc_w, "max": 2**(w-1) - 1})
        lines.append("    localparam signed [ACC_W-1:0] SAT_MIN = -%(acc)d'sd%(min)d;" % {"acc": acc_w, "min": 2**(w-1)})
        lines.append("    function signed [W-1:0] sat_clip;")
        lines.append("        input signed [ACC_W-1:0] v;")
        lines.append("        begin")
        lines.append("            if (v > SAT_MAX)")
        lines.append("                sat_clip = SAT_MAX[W-1:0];")
        lines.append("            else if (v < SAT_MIN)")
        lines.append("                sat_clip = SAT_MIN[W-1:0];")
        lines.append("            else")
        lines.append("                sat_clip = v[W-1:0];")
        lines.append("        end")
        lines.append("    endfunction")
    lines.append("    always @(posedge clk or negedge rst_n) begin")
    lines.append("        if (!rst_n) begin")
    lines.append("            req_q <= 1'b0;")
    lines.append("            stage_q <= 1'b0;")
    lines.append("            for (i = 0; i < 133; i = i + 1)")
    lines.append("                x[i] <= {W{1'b0}};")
    lines.append("        end else begin")
    lines.append("            req_q <= request_valid;")
    lines.append("            if (request_valid) begin")
    lines.append("                stage_q <= stage_a5;")
    lines.append("                for (i = 0; i < 133; i = i + 1)")
    lines.append("                    x[i] <= mvm_input[i*W +: W];")
    lines.append("            end")
    lines.append("        end")
    lines.append("    end")
    lines.append("    always @(*) begin")
    lines.append("        mvm_valid = req_q;")
    lines.append("        mvm_data  = {95*W{1'b0}};")
    lines.append("        if (req_q && !stage_q) begin")
    assign_expr = "sat_clip(acc)" if sat_out else "acc[W-1:0]"
    for col in range(EDGE_COUNT):
        rows = [int(r) for r in a2[:, col].nonzero()[0]]
        terms = " + ".join("$signed(x[%d])" % r for r in rows)
        lines.append("            acc = %s;" % terms)
        lines.append("            mvm_data[%d*W +: W] = %s;" % (col, assign_expr))
    lines.append("        end else if (req_q && stage_q) begin")
    for col in range(N):
        rows = [int(r) for r in a5[:, col].nonzero()[0]]
        terms = " + ".join("$signed(x[%d])" % r for r in rows)
        lines.append("            acc = %s;" % terms)
        lines.append("            mvm_data[%d*W +: W] = %s;" % (col, assign_expr))
    lines.append("        end")
    lines.append("    end")
    lines.append("endmodule")
    lines.append("")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--width", type=int, default=16,
                    help="message width W in bits (v1 default 16 = Q8.8)")
    ap.add_argument("--acc-extra", type=int, default=5,
                    help="guard bits above W for the MVM accumulator")
    ap.add_argument("--sat-out", action="store_true",
                    help="saturate MVM output to W-bit range (else truncate)")
    ap.add_argument("--out-dir", default="rtl",
                    help="output directory under LDPC_digital (relative)")
    args = ap.parse_args()

    graph = graph_metadata()
    a2, a5 = construct_all_one_matrices()
    rtl = ROOT / args.out_dir
    sim = ROOT / "sim"
    rtl.mkdir(parents=True, exist_ok=True)
    sim.mkdir(parents=True, exist_ok=True)
    write_graph_vh(rtl / "ldpc_graph.vh", graph)
    write_mvm_fpga(rtl / "ldpc_mvm.v", a2, a5,
                   w=args.width, acc_extra=args.acc_extra, sat_out=args.sat_out)
    print("wrote", rtl / "ldpc_graph.vh")
    print("wrote", rtl / "ldpc_mvm.v")
    print("N=%d K=%d M=%d E=%d max_deg=%d" % (
        N, K, M, EDGE_COUNT, max(len(e) for e in graph["by_check"])))


if __name__ == "__main__":
    main()
