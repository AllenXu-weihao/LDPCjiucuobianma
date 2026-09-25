`timescale 1ns / 1ps
// Dumps only the decoder handshake so the VCD stays small.
module dump_wave;
    initial begin
        $dumpfile("sim/ldpc_fpga_func.vcd");
        $dumpvars(0, tb_ldpc_decoder.clk);
        $dumpvars(0, tb_ldpc_decoder.rst_n);
        $dumpvars(0, tb_ldpc_decoder.start);
        $dumpvars(0, tb_ldpc_decoder.phase);
        $dumpvars(0, tb_ldpc_decoder.iteration);
        $dumpvars(0, tb_ldpc_decoder.iteration_valid);
        $dumpvars(0, tb_ldpc_decoder.result_valid);
        $dumpvars(0, tb_ldpc_decoder.syndrome_weight);
        $dumpvars(0, tb_ldpc_decoder.hard_bits);
    end
endmodule
