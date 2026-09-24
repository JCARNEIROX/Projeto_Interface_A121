`timescale 1ns/1ps
`default_nettype none

// Physical link for exactly one A121: SPI mode 0, 16 bits, MSB first.
// The controller above this module composes commands, handles IRQ timeouts,
// calibration, program loading and interpretation of the received words.
module a121_spi_master #(
    parameter integer HALF_PERIOD_CYCLES = 4,
    parameter integer STARTUP_CYCLES = 100_000
) (
    input  logic        clk,
    input  logic        rst_n,         // synchronous active-low reset
    input  logic        enable_req,
    output logic        a121_enable,
    input  logic        a121_interrupt,
    output logic        irq_level,     // synchronized, valid after startup
    output logic        sensor_ready,
    input  logic        tx_valid,
    output logic        tx_ready,
    input  logic [15:0] tx_data,
    input  logic        tx_last,       // 0: hold SS low for another word
    output logic        rx_valid,
    input  logic        rx_ready,
    output logic [15:0] rx_data,
    output logic        a121_ss_n,
    output logic        a121_sck,
    output logic        a121_mosi,
    input  logic        a121_miso
);
    localparam integer START_W = (STARTUP_CYCLES > 1) ? $clog2(STARTUP_CYCLES + 1) : 1;
    localparam integer HALF_W  = (HALF_PERIOD_CYCLES > 1) ? $clog2(HALF_PERIOD_CYCLES) : 1;

    typedef enum logic [2:0] {IDLE, SELECT_SS, TRANSFER, END_HOLD, RESPONSE} state_t;
    state_t state;
    logic [START_W-1:0] startup_left;
    logic [HALF_W-1:0] half_left;
    logic [3:0] bit_index;
    logic [15:0] tx_word, rx_shift;
    logic last_word;
    (* ASYNC_REG = "TRUE" *) logic irq_meta, irq_sync;

    assign sensor_ready = rst_n && enable_req && a121_enable && startup_left == 0;
    assign irq_level = sensor_ready && irq_sync;
    assign tx_ready = sensor_ready && state == IDLE;
    assign rx_valid = sensor_ready && state == RESPONSE;

    always_ff @(posedge clk) begin
        if (!rst_n || !enable_req) begin
            a121_enable <= 1'b0;
            irq_meta    <= 1'b0;
            irq_sync    <= 1'b0;
            startup_left <= START_W'(STARTUP_CYCLES);
            state       <= IDLE;
            a121_ss_n   <= 1'b1;
            a121_sck    <= 1'b0;
            a121_mosi   <= 1'b0;
            rx_data     <= '0;
            rx_shift    <= '0;
            tx_word     <= '0;
            bit_index   <= '0;
            half_left   <= '0;
            last_word   <= 1'b0;
        end else begin
            a121_enable <= 1'b1;
            irq_meta <= a121_interrupt;
            irq_sync <= irq_meta;
            if (!a121_enable)
                startup_left <= START_W'(STARTUP_CYCLES);
            else if (startup_left != 0)
                startup_left <= startup_left - 1'b1;

            case (state)
                IDLE: if (tx_valid && tx_ready) begin
                    tx_word   <= tx_data;
                    last_word <= tx_last;
                    rx_shift  <= '0;
                    bit_index <= 4'd15;
                    state     <= SELECT_SS;
                end
                SELECT_SS: begin
                    a121_ss_n <= 1'b0;
                    a121_mosi <= tx_word[15];
                    half_left <= HALF_W'(HALF_PERIOD_CYCLES - 1);
                    state     <= TRANSFER;
                end
                TRANSFER: if (half_left != 0) begin
                    half_left <= half_left - 1'b1;
                end else begin
                    half_left <= HALF_W'(HALF_PERIOD_CYCLES - 1);
                    a121_sck <= ~a121_sck;
                    if (!a121_sck) begin
                        rx_shift <= {rx_shift[14:0], a121_miso};
                    end else if (bit_index == 0) begin
                        rx_data <= rx_shift;
                        state <= END_HOLD;
                    end else begin
                        bit_index <= bit_index - 1'b1;
                        a121_mosi <= tx_word[bit_index - 1'b1];
                    end
                end
                END_HOLD: if (half_left != 0) begin
                    half_left <= half_left - 1'b1;
                end else begin
                    if (last_word) a121_ss_n <= 1'b1;
                    state <= RESPONSE;
                end
                RESPONSE: if (rx_valid && rx_ready) state <= IDLE;
                default: begin
                    state <= IDLE;
                    a121_ss_n <= 1'b1;
                    a121_sck <= 1'b0;
                end
            endcase
        end
    end

    // synthesis translate_off
    initial begin
        if (HALF_PERIOD_CYCLES < 1) $fatal(1, "HALF_PERIOD_CYCLES must be >= 1");
        if (STARTUP_CYCLES < 1) $fatal(1, "STARTUP_CYCLES must be >= 1");
    end
    // synthesis translate_on
endmodule
`default_nettype wire
