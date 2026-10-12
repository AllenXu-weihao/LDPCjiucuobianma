// Functional models generated from NangateOpenCellLibrary_typical.lib
// Simulation only. Sequential cells initialize to 0.
`timescale 1ns/1ps

module DFFR_X1 (
  D, RN, CK, Q, QN
);
  input D;
  input RN;
  input CK;
  output Q;
  output QN;
  reg IQ;
  initial IQ = 1'b0;
  always @(negedge RN or posedge CK) begin
    if ((~RN)) IQ <= 1'b0;
    else IQ <= D;
  end
  assign Q = IQ;
  assign QN = (~IQ);
endmodule

module FA_X1 (
  A, B, CI, CO, S
);
  input A;
  input B;
  input CI;
  output CO;
  output S;
  assign CO = ((A & B) | (CI & (A | B)));
  assign S = (CI ^ (A ^ B));
endmodule

module BUF_X4 (
  A, Z
);
  input A;
  output Z;
  assign Z = A;
endmodule

module OAI21_X1 (
  A, B1, B2, ZN
);
  input A;
  input B1;
  input B2;
  output ZN;
  assign ZN = (~(A & (B1 | B2)));
endmodule

module NOR2_X1 (
  A1, A2, ZN
);
  input A1;
  input A2;
  output ZN;
  assign ZN = (~(A1 | A2));
endmodule

module AOI211_X1 (
  A, B, C1, C2, ZN
);
  input A;
  input B;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((C1 & C2) | B) | A));
endmodule

module NAND2_X1 (
  A1, A2, ZN
);
  input A1;
  input A2;
  output ZN;
  assign ZN = (~(A1 & A2));
endmodule

module OAI211_X1 (
  A, B, C1, C2, ZN
);
  input A;
  input B;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((C1 | C2) & A) & B));
endmodule

module AOI211_X2 (
  A, B, C1, C2, ZN
);
  input A;
  input B;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((C1 & C2) | B) | A));
endmodule

module OAI22_X1 (
  A1, A2, B1, B2, ZN
);
  input A1;
  input A2;
  input B1;
  input B2;
  output ZN;
  assign ZN = (~((A1 | A2) & (B1 | B2)));
endmodule

module OAI221_X1 (
  A, B1, B2, C1, C2, ZN
);
  input A;
  input B1;
  input B2;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((C1 | C2) & A) & (B1 | B2)));
endmodule

module AOI22_X1 (
  A1, A2, B1, B2, ZN
);
  input A1;
  input A2;
  input B1;
  input B2;
  output ZN;
  assign ZN = (~((A1 & A2) | (B1 & B2)));
endmodule

module AOI221_X1 (
  A, B1, B2, C1, C2, ZN
);
  input A;
  input B1;
  input B2;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((C1 & C2) | A) | (B1 & B2)));
endmodule

module INV_X1 (
  A, ZN
);
  input A;
  output ZN;
  assign ZN = (~A);
endmodule

module AOI21_X1 (
  A, B1, B2, ZN
);
  input A;
  input B1;
  input B2;
  output ZN;
  assign ZN = (~(A | (B1 & B2)));
endmodule

module OR3_X1 (
  A1, A2, A3, ZN
);
  input A1;
  input A2;
  input A3;
  output ZN;
  assign ZN = ((A1 | A2) | A3);
endmodule

module AND2_X1 (
  A1, A2, ZN
);
  input A1;
  input A2;
  output ZN;
  assign ZN = (A1 & A2);
endmodule

module XNOR2_X1 (
  A, B, ZN
);
  input A;
  input B;
  output ZN;
  assign ZN = (~(A ^ B));
endmodule

module AOI222_X1 (
  A1, A2, B1, B2, C1, C2, ZN
);
  input A1;
  input A2;
  input B1;
  input B2;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((A1 & A2) | (B1 & B2)) | (C1 & C2)));
endmodule

module XOR2_X1 (
  A, B, Z
);
  input A;
  input B;
  output Z;
  assign Z = (A ^ B);
endmodule

module AOI221_X4 (
  A, B1, B2, C1, C2, ZN
);
  input A;
  input B1;
  input B2;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(~(~(((C1 & C2) | A) | (B1 & B2)))));
endmodule

module NOR3_X1 (
  A1, A2, A3, ZN
);
  input A1;
  input A2;
  input A3;
  output ZN;
  assign ZN = (~((A1 | A2) | A3));
endmodule

module OR2_X1 (
  A1, A2, ZN
);
  input A1;
  input A2;
  output ZN;
  assign ZN = (A1 | A2);
endmodule

module NAND3_X1 (
  A1, A2, A3, ZN
);
  input A1;
  input A2;
  input A3;
  output ZN;
  assign ZN = (~((A1 & A2) & A3));
endmodule

module OAI222_X1 (
  A1, A2, B1, B2, C1, C2, ZN
);
  input A1;
  input A2;
  input B1;
  input B2;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((A1 | A2) & (B1 | B2)) & (C1 | C2)));
endmodule

module AOI211_X4 (
  A, B, C1, C2, ZN
);
  input A;
  input B;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(~(~(((C1 & C2) | B) | A))));
endmodule

module NOR4_X1 (
  A1, A2, A3, A4, ZN
);
  input A1;
  input A2;
  input A3;
  input A4;
  output ZN;
  assign ZN = (~(((A1 | A2) | A3) | A4));
endmodule

module CLKBUF_X1 (
  A, Z
);
  input A;
  output Z;
  assign Z = A;
endmodule

module CLKBUF_X2 (
  A, Z
);
  input A;
  output Z;
  assign Z = A;
endmodule

module INV_X2 (
  A, ZN
);
  input A;
  output ZN;
  assign ZN = (~A);
endmodule

module AND2_X2 (
  A1, A2, ZN
);
  input A1;
  input A2;
  output ZN;
  assign ZN = (A1 & A2);
endmodule

module OAI33_X1 (
  A1, A2, A3, B1, B2, B3, ZN
);
  input A1;
  input A2;
  input A3;
  input B1;
  input B2;
  input B3;
  output ZN;
  assign ZN = (~(((A1 | A2) | A3) & ((B1 | B2) | B3)));
endmodule

module MUX2_X1 (
  A, B, S, Z
);
  input A;
  input B;
  input S;
  output Z;
  assign Z = ((S & B) | (A & (~S)));
endmodule

module NAND4_X1 (
  A1, A2, A3, A4, ZN
);
  input A1;
  input A2;
  input A3;
  input A4;
  output ZN;
  assign ZN = (~(((A1 & A2) & A3) & A4));
endmodule

module NOR4_X2 (
  A1, A2, A3, A4, ZN
);
  input A1;
  input A2;
  input A3;
  input A4;
  output ZN;
  assign ZN = (~(((A1 | A2) | A3) | A4));
endmodule

module OR4_X1 (
  A1, A2, A3, A4, ZN
);
  input A1;
  input A2;
  input A3;
  input A4;
  output ZN;
  assign ZN = (((A1 | A2) | A3) | A4);
endmodule

module AOI222_X2 (
  A1, A2, B1, B2, C1, C2, ZN
);
  input A1;
  input A2;
  input B1;
  input B2;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(((A1 & A2) | (B1 & B2)) | (C1 & C2)));
endmodule

module AOI222_X4 (
  A1, A2, B1, B2, C1, C2, ZN
);
  input A1;
  input A2;
  input B1;
  input B2;
  input C1;
  input C2;
  output ZN;
  assign ZN = (~(~(~(((A1 & A2) | (B1 & B2)) | (C1 & C2)))));
endmodule

module DFFS_X1 (
  D, SN, CK, Q, QN
);
  input D;
  input SN;
  input CK;
  output Q;
  output QN;
  reg IQ;
  initial IQ = 1'b0;
  always @(negedge SN or posedge CK) begin
    if ((~SN)) IQ <= 1'b1;
    else IQ <= D;
  end
  assign Q = IQ;
  assign QN = (~IQ);
endmodule

module INV_X8 (
  A, ZN
);
  input A;
  output ZN;
  assign ZN = (~A);
endmodule

module NOR2_X4 (
  A1, A2, ZN
);
  input A1;
  input A2;
  output ZN;
  assign ZN = (~(A1 | A2));
endmodule

module NOR3_X4 (
  A1, A2, A3, ZN
);
  input A1;
  input A2;
  input A3;
  output ZN;
  assign ZN = (~((A1 | A2) | A3));
endmodule
