`timescale 1ns / 1ps
// AX7035 board wrapper. MATLAB decoder stays on-chip (ldpc_fpga_top).
// KEY1: demo Lch=2.0 Q8.8 (MATLAB default all-zero example).
// UART 115200: 76 bytes little-endian int16 x 38, then decode.
// Reply: 0xA5, syndrome, 5-byte hard_bits (bit0 = v0), 0x5A.
// LED active-low: LED1 done, LED2 syn==0, LED3 busy, LED4 uart-rx.

module ldpc_board_top (
    input  wire clk_50m,
    input  wire rst_n,
    input  wire key1_n,
    input  wire uart_rxd,
    output wire uart_txd,
    output wire [3:0] led_n
);

    // 50 MHz / 4 = 12.5 MHz. Min-Sum combo path does not close at 50 MHz.
    reg [1:0] div;
    wire clk;
    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n)
            div <= 2'd0;
        else
            div <= div + 2'd1;
    end
    BUFG u_clkdiv_bufg (.I(div[1]), .O(clk));

    localparam integer W = 16;
    localparam integer CLKS_PER_BIT = 108;
    localparam [15:0] LLR_TWO = 16'sd512;

    wire rx_valid;
    wire [7:0] rx_data;
    wire tx_busy;
    reg        tx_start;
    reg  [7:0] tx_data;

    ldpc_uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst_n(rst_n), .rxd(uart_rxd),
        .valid(rx_valid), .data(rx_data)
    );
    ldpc_uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst_n(rst_n), .start(tx_start), .data(tx_data),
        .busy(tx_busy), .txd(uart_txd)
    );

    reg [19:0] db_cnt;
    reg key_q, key_qq, key_d;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            db_cnt <= 20'd0;
            key_d  <= 1'b1;
            key_q  <= 1'b1;
            key_qq <= 1'b1;
        end else begin
            if (key1_n == key_d)
                db_cnt <= 20'd0;
            else if (db_cnt == 20'd1000000)
                key_d <= key1_n;
            else
                db_cnt <= db_cnt + 20'd1;
            key_q  <= key_d;
            key_qq <= key_q;
        end
    end
    wire key1_fall = key_qq & ~key_q;

    reg [38*W-1:0] lch_flat;
    reg            start;
    wire           result_valid;
    wire [37:0]    hard_bits;
    wire [3:0]     syndrome_weight;
    wire [2:0]     phase;
    wire           iteration_valid;
    wire [3:0]     iteration;
    wire [38*W-1:0] posterior_flat;
    wire [24:0]    information_bits;
    wire [12:0]    syndrome_bits;

    ldpc_fpga_top #(.W(W), .DEPLOYED(1)) u_core (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .iterations(4'd6),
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

    integer i;
    reg [6:0]  byte_i;
    reg [2:0]  tx_i;
    reg        busy_dec;
    reg        sending;
    reg        result_q;
    wire       result_rise = result_valid & ~result_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lch_flat  <= {38*W{1'b0}};
            start     <= 1'b0;
            byte_i    <= 7'd0;
            tx_i      <= 3'd0;
            tx_start  <= 1'b0;
            tx_data   <= 8'd0;
            busy_dec  <= 1'b0;
            sending   <= 1'b0;
            result_q  <= 1'b0;
        end else begin
            start    <= 1'b0;
            tx_start <= 1'b0;
            result_q <= result_valid;

            if (rx_valid && !busy_dec) begin
                lch_flat[byte_i*8 +: 8] <= rx_data;
                if (byte_i == 7'd75) begin
                    byte_i   <= 7'd0;
                    start    <= 1'b1;
                    busy_dec <= 1'b1;
                end else
                    byte_i <= byte_i + 7'd1;
            end else if (key1_fall && !busy_dec && byte_i == 7'd0) begin
                for (i = 0; i < 38; i = i + 1)
                    lch_flat[i*W +: W] <= LLR_TWO;
                start    <= 1'b1;
                busy_dec <= 1'b1;
            end

            if (result_rise) begin
                sending <= 1'b1;
                tx_i    <= 3'd0;
            end

            if (sending && !tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                case (tx_i)
                    3'd0: tx_data <= 8'hA5;
                    3'd1: tx_data <= {4'd0, syndrome_weight};
                    3'd2: tx_data <= hard_bits[7:0];
                    3'd3: tx_data <= hard_bits[15:8];
                    3'd4: tx_data <= hard_bits[23:16];
                    3'd5: tx_data <= hard_bits[31:24];
                    3'd6: tx_data <= {2'b00, hard_bits[37:32]};
                    default: tx_data <= 8'h5A;
                endcase
                if (tx_i == 3'd7) begin
                    sending  <= 1'b0;
                    busy_dec <= 1'b0;
                    tx_i     <= 3'd0;
                end else
                    tx_i <= tx_i + 3'd1;
            end
        end
    end

    assign led_n[0] = ~result_valid;
    assign led_n[1] = ~(result_valid && (syndrome_weight == 4'd0));
    assign led_n[2] = ~busy_dec;
    assign led_n[3] = ~rx_valid;

endmodule
