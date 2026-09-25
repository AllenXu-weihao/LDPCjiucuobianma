`timescale 1ns / 1ps
// AX7035 board wrapper. MATLAB decoder stays on-chip (ldpc_fpga_top).
// Version 3: MMCM turns the 50 MHz pin into a 12.5 MHz single clock
// domain (50/4, exact). Core, UART and LEDs all run at 12.5 MHz.
// KEY1: demo Lch=+2.0 stored as Q4.1 value 4.
// UART 115200: 76 bytes little-endian int16 Q8.8 x 38.
// Each word is rounded and saturated to 6-bit Q4.1 before the decoder.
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

    // MMCM: VCO = 50 MHz x 16 = 800 MHz, CLKOUT0 = 800 / 64 = 12.5 MHz.
    wire clk_12m5;
    wire mmcm_locked;
    wire clk_fb;
    MMCME2_BASE #(
        .BANDWIDTH("OPTIMIZED"),
        .CLKIN1_PERIOD(20.000),
        .CLKFBOUT_MULT_F(16.0),
        .DIVCLK_DIVIDE(1),
        .CLKOUT0_DIVIDE_F(64.0),
        .STARTUP_WAIT("FALSE")
    ) u_mmcm (
        .CLKIN1(clk_50m),
        .CLKFBIN(clk_fb),
        .CLKFBOUT(clk_fb),
        .CLKOUT0(clk_12m5),
        .LOCKED(mmcm_locked),
        .RST(1'b0),
        .PWRDWN(1'b0),
        .CLKFBOUTB(),
        .CLKOUT0B(),
        .CLKOUT1(),
        .CLKOUT1B(),
        .CLKOUT2(),
        .CLKOUT2B(),
        .CLKOUT3(),
        .CLKOUT3B(),
        .CLKOUT4(),
        .CLKOUT5(),
        .CLKOUT6()
    );

    // Async assert on MMCM unlock, sync release after lock.
    reg rst_meta, rst_sync;
    always @(posedge clk_12m5 or negedge mmcm_locked) begin
        if (!mmcm_locked) begin
            rst_meta <= 1'b0;
            rst_sync <= 1'b0;
        end else begin
            rst_meta <= 1'b1;
            rst_sync <= rst_meta;
        end
    end
    wire rst_core_n = rst_sync;
    wire clk = clk_12m5;

    localparam integer W = 6;
    localparam integer CLKS_PER_BIT = 109; // 12.5e6/115200, baud err -0.45%
    localparam signed [W-1:0] LLR_TWO = 6'sd4; // +2.0 in Q4.1

    wire rx_valid;
    wire [7:0] rx_data;
    wire tx_busy;
    reg        tx_start;
    reg  [7:0] tx_data;

    ldpc_uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst_n(rst_core_n), .rxd(uart_rxd),
        .valid(rx_valid), .data(rx_data)
    );
    ldpc_uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst_n(rst_core_n), .start(tx_start), .data(tx_data),
        .busy(tx_busy), .txd(uart_txd)
    );

    reg [21:0] db_cnt;
    reg key_q, key_qq, key_d;
    always @(posedge clk or negedge rst_core_n) begin
        if (!rst_core_n) begin
            db_cnt <= 22'd0;
            key_d  <= 1'b1;
            key_q  <= 1'b1;
            key_qq <= 1'b1;
        end else begin
            if (key1_n == key_d)
                db_cnt <= 22'd0;
            else if (db_cnt == 22'd4000000)
                key_d <= key1_n;
            else
                db_cnt <= db_cnt + 22'd1;
            key_q  <= key_d;
            key_qq <= key_q;
        end
    end
    wire key1_fall = key_qq & ~key_q;

    function automatic signed [5:0] q88_to_q41;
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
                q88_to_q41 = 6'sd31;
            else if (q < -17'sd32)
                q88_to_q41 = -6'sd32;
            else
                q88_to_q41 = q[5:0];
        end
    endfunction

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
        .rst_n(rst_core_n),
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
    reg [7:0]  rx_lo;
    reg [2:0]  tx_i;
    reg        busy_dec;
    reg        sending;
    reg        result_q;
    wire       result_rise = result_valid & ~result_q;

    always @(posedge clk or negedge rst_core_n) begin
        if (!rst_core_n) begin
            lch_flat  <= {38*W{1'b0}};
            start     <= 1'b0;
            byte_i    <= 7'd0;
            rx_lo     <= 8'd0;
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
                if (byte_i[0] == 1'b0)
                    rx_lo <= rx_data;
                else
                    lch_flat[byte_i[6:1]*W +: W] <= q88_to_q41({rx_data, rx_lo});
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
