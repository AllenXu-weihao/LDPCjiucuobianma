// Auto-generated. Do not edit.
// Source: LDPC_python.graph_metadata() / parity_check_matrix().
// Included per-module; no include-guard (Vivado 2018.3).

// Check-node degree. Index 0 .. 12.
function [3:0] ldpc_chk_deg;
    input [3:0] chk;
    begin
        case (chk)
            4'd0: ldpc_chk_deg = 4'd7;
            4'd1: ldpc_chk_deg = 4'd7;
            4'd2: ldpc_chk_deg = 4'd7;
            4'd3: ldpc_chk_deg = 4'd7;
            4'd4: ldpc_chk_deg = 4'd7;
            4'd5: ldpc_chk_deg = 4'd8;
            4'd6: ldpc_chk_deg = 4'd8;
            4'd7: ldpc_chk_deg = 4'd7;
            4'd8: ldpc_chk_deg = 4'd7;
            4'd9: ldpc_chk_deg = 4'd7;
            4'd10: ldpc_chk_deg = 4'd7;
            4'd11: ldpc_chk_deg = 4'd8;
            4'd12: ldpc_chk_deg = 4'd8;
            default: ldpc_chk_deg = 4'd0;
        endcase
    end
endfunction

// Local slot k of check c -> global edge 0..94.
function [6:0] ldpc_chk_edge;
    input [3:0] chk;
    input [2:0] slot;
    begin
        case ({chk, slot})
            {4'd0, 3'd0}: ldpc_chk_edge = 7'd6;
            {4'd0, 3'd1}: ldpc_chk_edge = 7'd24;
            {4'd0, 3'd2}: ldpc_chk_edge = 7'd33;
            {4'd0, 3'd3}: ldpc_chk_edge = 7'd36;
            {4'd0, 3'd4}: ldpc_chk_edge = 7'd45;
            {4'd0, 3'd5}: ldpc_chk_edge = 7'd64;
            {4'd0, 3'd6}: ldpc_chk_edge = 7'd70;
            {4'd1, 3'd0}: ldpc_chk_edge = 7'd0;
            {4'd1, 3'd1}: ldpc_chk_edge = 7'd18;
            {4'd1, 3'd2}: ldpc_chk_edge = 7'd30;
            {4'd1, 3'd3}: ldpc_chk_edge = 7'd39;
            {4'd1, 3'd4}: ldpc_chk_edge = 7'd57;
            {4'd1, 3'd5}: ldpc_chk_edge = 7'd71;
            {4'd1, 3'd6}: ldpc_chk_edge = 7'd72;
            {4'd2, 3'd0}: ldpc_chk_edge = 7'd3;
            {4'd2, 3'd1}: ldpc_chk_edge = 7'd21;
            {4'd2, 3'd2}: ldpc_chk_edge = 7'd37;
            {4'd2, 3'd3}: ldpc_chk_edge = 7'd51;
            {4'd2, 3'd4}: ldpc_chk_edge = 7'd54;
            {4'd2, 3'd5}: ldpc_chk_edge = 7'd73;
            {4'd2, 3'd6}: ldpc_chk_edge = 7'd74;
            {4'd3, 3'd0}: ldpc_chk_edge = 7'd9;
            {4'd3, 3'd1}: ldpc_chk_edge = 7'd15;
            {4'd3, 3'd2}: ldpc_chk_edge = 7'd31;
            {4'd3, 3'd3}: ldpc_chk_edge = 7'd34;
            {4'd3, 3'd4}: ldpc_chk_edge = 7'd42;
            {4'd3, 3'd5}: ldpc_chk_edge = 7'd75;
            {4'd3, 3'd6}: ldpc_chk_edge = 7'd76;
            {4'd4, 3'd0}: ldpc_chk_edge = 7'd12;
            {4'd4, 3'd1}: ldpc_chk_edge = 7'd22;
            {4'd4, 3'd2}: ldpc_chk_edge = 7'd25;
            {4'd4, 3'd3}: ldpc_chk_edge = 7'd48;
            {4'd4, 3'd4}: ldpc_chk_edge = 7'd58;
            {4'd4, 3'd5}: ldpc_chk_edge = 7'd77;
            {4'd4, 3'd6}: ldpc_chk_edge = 7'd78;
            {4'd5, 3'd0}: ldpc_chk_edge = 7'd10;
            {4'd5, 3'd1}: ldpc_chk_edge = 7'd19;
            {4'd5, 3'd2}: ldpc_chk_edge = 7'd27;
            {4'd5, 3'd3}: ldpc_chk_edge = 7'd52;
            {4'd5, 3'd4}: ldpc_chk_edge = 7'd65;
            {4'd5, 3'd5}: ldpc_chk_edge = 7'd68;
            {4'd5, 3'd6}: ldpc_chk_edge = 7'd79;
            {4'd5, 3'd7}: ldpc_chk_edge = 7'd80;
            {4'd6, 3'd0}: ldpc_chk_edge = 7'd4;
            {4'd6, 3'd1}: ldpc_chk_edge = 7'd13;
            {4'd6, 3'd2}: ldpc_chk_edge = 7'd35;
            {4'd6, 3'd3}: ldpc_chk_edge = 7'd40;
            {4'd6, 3'd4}: ldpc_chk_edge = 7'd60;
            {4'd6, 3'd5}: ldpc_chk_edge = 7'd66;
            {4'd6, 3'd6}: ldpc_chk_edge = 7'd81;
            {4'd6, 3'd7}: ldpc_chk_edge = 7'd82;
            {4'd7, 3'd0}: ldpc_chk_edge = 7'd1;
            {4'd7, 3'd1}: ldpc_chk_edge = 7'd26;
            {4'd7, 3'd2}: ldpc_chk_edge = 7'd28;
            {4'd7, 3'd3}: ldpc_chk_edge = 7'd43;
            {4'd7, 3'd4}: ldpc_chk_edge = 7'd55;
            {4'd7, 3'd5}: ldpc_chk_edge = 7'd83;
            {4'd7, 3'd6}: ldpc_chk_edge = 7'd84;
            {4'd8, 3'd0}: ldpc_chk_edge = 7'd7;
            {4'd8, 3'd1}: ldpc_chk_edge = 7'd16;
            {4'd8, 3'd2}: ldpc_chk_edge = 7'd41;
            {4'd8, 3'd3}: ldpc_chk_edge = 7'd49;
            {4'd8, 3'd4}: ldpc_chk_edge = 7'd53;
            {4'd8, 3'd5}: ldpc_chk_edge = 7'd85;
            {4'd8, 3'd6}: ldpc_chk_edge = 7'd86;
            {4'd9, 3'd0}: ldpc_chk_edge = 7'd14;
            {4'd9, 3'd1}: ldpc_chk_edge = 7'd20;
            {4'd9, 3'd2}: ldpc_chk_edge = 7'd38;
            {4'd9, 3'd3}: ldpc_chk_edge = 7'd44;
            {4'd9, 3'd4}: ldpc_chk_edge = 7'd62;
            {4'd9, 3'd5}: ldpc_chk_edge = 7'd87;
            {4'd9, 3'd6}: ldpc_chk_edge = 7'd88;
            {4'd10, 3'd0}: ldpc_chk_edge = 7'd5;
            {4'd10, 3'd1}: ldpc_chk_edge = 7'd29;
            {4'd10, 3'd2}: ldpc_chk_edge = 7'd32;
            {4'd10, 3'd3}: ldpc_chk_edge = 7'd46;
            {4'd10, 3'd4}: ldpc_chk_edge = 7'd50;
            {4'd10, 3'd5}: ldpc_chk_edge = 7'd89;
            {4'd10, 3'd6}: ldpc_chk_edge = 7'd90;
            {4'd11, 3'd0}: ldpc_chk_edge = 7'd8;
            {4'd11, 3'd1}: ldpc_chk_edge = 7'd11;
            {4'd11, 3'd2}: ldpc_chk_edge = 7'd56;
            {4'd11, 3'd3}: ldpc_chk_edge = 7'd59;
            {4'd11, 3'd4}: ldpc_chk_edge = 7'd63;
            {4'd11, 3'd5}: ldpc_chk_edge = 7'd67;
            {4'd11, 3'd6}: ldpc_chk_edge = 7'd91;
            {4'd11, 3'd7}: ldpc_chk_edge = 7'd92;
            {4'd12, 3'd0}: ldpc_chk_edge = 7'd2;
            {4'd12, 3'd1}: ldpc_chk_edge = 7'd17;
            {4'd12, 3'd2}: ldpc_chk_edge = 7'd23;
            {4'd12, 3'd3}: ldpc_chk_edge = 7'd47;
            {4'd12, 3'd4}: ldpc_chk_edge = 7'd61;
            {4'd12, 3'd5}: ldpc_chk_edge = 7'd69;
            {4'd12, 3'd6}: ldpc_chk_edge = 7'd93;
            {4'd12, 3'd7}: ldpc_chk_edge = 7'd94;
            default: ldpc_chk_edge = 7'd0;
        endcase
    end
endfunction

// H row, bit j = variable j (LSB = v0).
function [37:0] ldpc_h_row;
    input [3:0] chk;
    begin
        case (chk)
            4'd0: ldpc_h_row = 38'b00000000000010010000001001100100000100;
            4'd1: ldpc_h_row = 38'b00000000000110000010000010010001000001;
            4'd2: ldpc_h_row = 38'b00000000001100000001100001000010000010;
            4'd3: ldpc_h_row = 38'b00000000011000000000000100110000101000;
            4'd4: ldpc_h_row = 38'b00000000110000000010010000000110010000;
            4'd5: ldpc_h_row = 38'b00000001100001010000100000001001001000;
            4'd6: ldpc_h_row = 38'b00000011000000100100000010100000010010;
            4'd7: ldpc_h_row = 38'b00000110000000000001000100001100000001;
            4'd8: ldpc_h_row = 38'b00001100000000000000110010000000100100;
            4'd9: ldpc_h_row = 38'b00011000000000001000000101000001010000;
            4'd10: ldpc_h_row = 38'b00110000000000000000011000011000000010;
            4'd11: ldpc_h_row = 38'b01100000000000101011000000000000001100;
            4'd12: ldpc_h_row = 38'b11000000000001000100001000000010100001;
            default: ldpc_h_row = 38'd0;
        endcase
    end
endfunction

