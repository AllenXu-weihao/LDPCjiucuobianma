`timescale 1ns / 1ps
// Self-contained FPGA top: FSM + on-chip digital A2/A5 + Min-Sum.

module tb_ldpc_decoder;

    localparam integer W = 16;

    reg clk;
    reg rst_n;
    reg start;
    reg [3:0] iterations;
    reg [38*W-1:0] lch_flat;

    wire result_valid;
    wire iteration_valid;
    wire [3:0] iteration;
    wire [38*W-1:0] posterior_flat;
    wire [37:0] hard_bits;
    wire [24:0] information_bits;
    wire [3:0] syndrome_weight;
    wire [12:0] syndrome_bits;
    wire [2:0] phase;

    integer k;
    integer cycles;
    integer fd;
    integer got;
    integer q;
    integer mismatch;
    reg        has_golden;
    reg [37:0] exp_hard;
    reg [3:0]  exp_syn;

    ldpc_fpga_top #(.W(W), .DEPLOYED(1)) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .iterations(iterations),
        .lch_flat(lch_flat),
        .result_valid(result_valid),
        .iteration_valid(iteration_valid),
        .iteration(iteration),
        .posterior_flat(posterior_flat),
        .hard_bits(hard_bits),
        .information_bits(information_bits),
        .syndrome_weight(syndrome_weight),
        .syndrome_bits(syndrome_bits),
        .phase(phase)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 1'b0;
        start = 1'b0;
        iterations = 4'd6;
        lch_flat = {38*W{1'b0}};
        has_golden = 1'b0;
        exp_syn = 4'd0;
        exp_hard = 38'd0;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);

        fd = $fopen("sim/golden_lch38.hex", "r");
        if (fd == 0) begin
            $display("WARN: no golden_lch38.hex, using Lch=2.0 Q8.8");
            for (k = 0; k < 38; k = k + 1)
                lch_flat[k*W +: W] = 16'sd512;
        end else begin
            for (k = 0; k < 38; k = k + 1) begin
                got = $fscanf(fd, "%h\n", q);
                lch_flat[k*W +: W] = q[15:0];
            end
            $fclose(fd);
        end

        fd = $fopen("sim/golden_result.txt", "r");
        if (fd != 0) begin
            got = $fscanf(fd, "syndrome=%d hard=%h", exp_syn, exp_hard);
            has_golden = 1'b1;
            $fclose(fd);
        end

        @(posedge clk);
        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        cycles = 0;
        while (!result_valid && cycles < 2000) begin
            @(posedge clk);
            cycles = cycles + 1;
        end
        @(posedge clk);

        if (!result_valid) begin
            $display("FAIL timeout phase=%0d", phase);
            $finish;
        end

        mismatch = 0;
        if (has_golden && hard_bits !== exp_hard) begin
            $display("FAIL hard got=%h exp=%h", hard_bits, exp_hard);
            mismatch = 1;
        end
        if (has_golden && syndrome_weight !== exp_syn) begin
            $display("FAIL syn got=%0d exp=%0d", syndrome_weight, exp_syn);
            mismatch = 1;
        end

        $display("LDPC pure-FPGA sim cycles=%0d hard=%h info=%h syn=%0d",
                 cycles, hard_bits, information_bits, syndrome_weight);
        if (mismatch)
            $display("FAIL");
        else
            $display("PASS");
        $finish;
    end

endmodule
