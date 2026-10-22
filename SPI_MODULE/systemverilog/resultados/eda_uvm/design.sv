`timescale 1ns/1ps
`default_nettype none // Evitar criação implícita de nets, que pode mascarar erros de digitação.

// Physical link for exactly one A121: SPI mode 0, words of 16 bits, MSB first.
// SPI interface to A121 responsible for the following:
// - Send the necessary program to initialize the A121 after power up;
// - Send commands to the A121 and receive responses from it;
// - Implemente SPI MODE 0 (CPOL=0, CPHA=0)

module a121_spi_master #(
    parameter integer HALF_PERIOD_CYCLES = 4, // Number of clk cycles for half the SPI clock period, must be >= 1
    parameter integer STARTUP_CYCLES = 100_000 // Number of clk cycles to wait after enabling the A121 before sending commands(2ms at 50MHz), must be >= 1
) (
    // -- Inputs Pins
    input  logic        clk,
    input  logic        rst_n, // Synchronous active low reset
    input  logic        enable_req, // Enable the request to the A121, must be high for at least STARTUP_CYCLES
    input  logic        a121_miso, // Data received from the A121
    input  logic        a121_interrupt, // Interrupt from the A121, active high, must be synchronized to clk domain
    input  logic        tx_valid, // 1: tx_data is valid, 0: ignore tx_data
    input  logic [15:0] tx_data, // Data to be sent to the A121
    input  logic        tx_last, // Information that this is the last word to be sent to the A121, used to deassert a121_ss_n
    input  logic        rx_ready, // Ready to receive data from the A121, 1: rx_data will be read, 0: delay reading rx_data until rx_ready is 1
    // -- Outputs Pins
    output logic [15:0] rx_data, // Data received from the A121
    output logic        a121_mosi, // Data sent to the A121
    output logic        a121_enable, // 1: A121 is enabled, 0: A121 is disabled
    output logic        irq_level, // synchronized, valid after startup
    output logic        sensor_ready, // 1: A121 is ready to receive commands, 0: A121 is not ready
    output logic        tx_ready, // 1: ready to send data to the A121, 0: not ready
    output logic        rx_valid, // 1: rx_data is available, 0: rx_data is not yet available
    output logic        a121_ss_n, // Active low chip select for the A121
    output logic        a121_sck // Clock for the A121
);
    // Example: STARTUP_CYCLES=100 gives START_W=7; HALF_PERIOD_CYCLES=4 gives HALF_W=2.
    localparam integer START_W = (STARTUP_CYCLES > 1) ? $clog2(STARTUP_CYCLES + 1) : 1;
    localparam integer HALF_W  = (HALF_PERIOD_CYCLES > 1) ? $clog2(HALF_PERIOD_CYCLES) : 1;

    typedef enum logic [2:0] {IDLE, SELECT_SS, TRANSFER, END_HOLD, RESPONSE} state_t;
    state_t state;
    logic [START_W-1:0] startup_left;
    logic [HALF_W-1:0] half_left;
    logic [3:0] bit_index;
    logic [15:0] tx_word, rx_shift;
    logic last_word;
    (* ASYNC_REG = "TRUE" *) logic irq_meta, irq_sync; // Garantir metaestabilidade do sinal de interrupção assíncrono vindo do A121

    assign sensor_ready = rst_n && enable_req && a121_enable && startup_left == 0;
    assign irq_level = sensor_ready && irq_sync;
    assign tx_ready = sensor_ready && state == IDLE;
    assign rx_valid = sensor_ready && state == RESPONSE;

    always_ff @(posedge clk) begin
        if (!rst_n || !enable_req) begin
            a121_enable <= 1'b0;
            irq_meta    <= 1'b0;
            irq_sync    <= 1'b0;
            startup_left <= START_W'(STARTUP_CYCLES); // Size cast, carrega o valor de STARTUP_CYCLES no registrador startup_left com Startup_W bits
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
            irq_meta <= a121_interrupt; // Sequência de registradores para sincronizar o sinal de interrupção assíncrono vindo do A121 com o clock clk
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
                    a121_mosi <= tx_word[15]; // MSB first
                    half_left <= HALF_W'(HALF_PERIOD_CYCLES - 1);
                    state     <= TRANSFER;
                end
                TRANSFER: if (half_left != 0) begin
                    half_left <= half_left - 1'b1;
                end else begin
                    half_left <= HALF_W'(HALF_PERIOD_CYCLES - 1);
                    a121_sck <= ~a121_sck;
                    if (!a121_sck) begin // CPHA=0, sample on rising edge, shift on falling edge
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
                    a121_sck <= 1'b0; // CPOL=0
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
`default_nettype wire // Restaurar o tipo de net padrão para evitar problemas em outros arquivos que não usam `default_nettype none`.
