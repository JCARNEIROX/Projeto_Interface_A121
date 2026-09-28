`timescale 1ns/1ps
`default_nettype none

// Evolution of modules/spi_master_system: synchronous ready/valid, one word
// outstanding. The 40-bit command layout is retained; see ../README.md.
module spi_master_system_sv #(
    parameter integer N_SLAVES = 4,
    parameter integer MAX_BITS = 16
) (
    input  logic clk,
    input  logic rst_n,          // synchronous, active low
    input  logic cmd_valid,
    input  logic [39:0] cmd_data,
    input  logic rsp_ready,
    output logic [N_SLAVES-1:0] cs,
    output logic sclk,
    output logic mosi,
    input  logic miso,
    output logic cmd_ready,
    output logic rsp_valid,
    output logic [15:0] rsp_data,
    output logic rsp_error   
    
);
    typedef enum logic [2:0] {
        IDLE, SELECT_CS, TRANSFER, END_HOLD, RESPONSE
    } state_t;
    state_t state;

    logic [15:0] tx_word, rx_word;
    logic [7:0] half_period, timer;
    logic [3:0] bit_index;
    logic cpol, cpha, hold_cs, daisy;
    logic [1:0] slave_id;
    logic [7:0] requested_div;
    logic invalid_cmd, selected;

    assign selected = (cs != {N_SLAVES{1'b1}});
    assign requested_div = (cmd_data[31:24] == 0) ? 8'd1 : cmd_data[31:24];
    assign cmd_ready = rst_n && state == IDLE;
    assign rsp_valid = rst_n && state == RESPONSE;

    // During a held-CS transaction, routing, mode and frequency stay fixed.
    // Invalid commands return an error without altering the bus/held session.
    assign invalid_cmd = (cmd_data[39:38] != 0) ||
                         (cmd_data[23:16] == 0) ||
                         (cmd_data[23:16] > MAX_BITS) ||
                         (!cmd_data[36] && (cmd_data[35:34] >= N_SLAVES)) ||
                         (selected && (
                             cmd_data[33] != cpol || cmd_data[32] != cpha ||
                             cmd_data[36] != daisy ||
                             (!daisy && cmd_data[35:34] != slave_id) ||
                             requested_div != half_period));

    // No internal clock domain: all registers use clk; SCLK is a registered
    // output. MISO must meet the timing constraints relative to these samples.
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state       <= IDLE;
            cs          <= '1;
            sclk        <= 1'b0;
            mosi        <= 1'b0;
            rsp_data    <= '0;
            rsp_error   <= 1'b0;
            tx_word     <= '0;
            rx_word     <= '0;
            half_period <= 8'd1;
            timer       <= '0;
            bit_index   <= '0;
            cpol        <= 1'b0;
            cpha        <= 1'b0;
            hold_cs     <= 1'b0;
            daisy       <= 1'b0;
            slave_id    <= '0;
        end else begin
            case (state)
                IDLE: if (cmd_valid && cmd_ready) begin
                    rsp_error <= invalid_cmd;
                    if (invalid_cmd) begin
                        rsp_data <= '0;
                        state <= RESPONSE;
                    end else begin
                        // Capture every field on the accepting clock edge.
                        tx_word     <= cmd_data[15:0];
                        rx_word     <= '0;
                        bit_index   <= 4'(cmd_data[23:16] - 1'b1);
                        half_period <= requested_div;
                        cpol        <= cmd_data[33];
                        cpha        <= cmd_data[32];
                        slave_id    <= cmd_data[35:34];
                        daisy       <= cmd_data[36];
                        hold_cs     <= cmd_data[37];
                        // Change CPOL while CS is still inactive. A held
                        // transaction has already passed the mode check.
                        sclk        <= cmd_data[33];
                        state       <= SELECT_CS;
                    end
                end
                SELECT_CS: begin
                    cs <= ~(N_SLAVES'(1) << (daisy ? 2'd0 : slave_id));
                    // CPHA=0 needs its first bit before the first edge.
                    if (!cpha) mosi <= tx_word[bit_index];
                    timer <= half_period - 1'b1;
                    state <= TRANSFER;
                end
                TRANSFER: begin
                    if (timer != 0) timer <= timer - 1'b1;
                    else begin
                        timer <= half_period - 1'b1;
                        sclk <= ~sclk;
                        if (sclk == cpol) begin // leading edge
                            if (cpha) mosi <= tx_word[bit_index];
                            else rx_word <= {rx_word[14:0], miso};
                        end else begin          // trailing edge
                            if (cpha) rx_word <= {rx_word[14:0], miso};
                            if (bit_index == 0) begin
                                rsp_data <= cpha ? {rx_word[14:0], miso} : rx_word;
                                // Stop on the last trailing edge itself.
                                state <= END_HOLD;
                            end else begin
                                bit_index <= bit_index - 1'b1;
                                if (!cpha) mosi <= tx_word[bit_index - 1'b1];
                            end
                        end
                    end
                end
                END_HOLD: begin
                    // Keep CS active for one half-period after the last edge.
                    if (timer != 0) timer <= timer - 1'b1;
                    else begin
                        if (!hold_cs) cs <= '1;
                        state <= RESPONSE;
                    end
                end
                RESPONSE: if (rsp_valid && rsp_ready) state <= IDLE;
                default: begin
                    state <= IDLE;
                    cs <= '1;
                    sclk <= cpol;
                end
            endcase
        end
    end

    // Elaboration/simulation guard; the external command/data widths are fixed.
    // synthesis translate_off
    initial begin
        if (N_SLAVES < 1 || N_SLAVES > 4) $fatal(1, "N_SLAVES must be 1..4");
        if (MAX_BITS < 1 || MAX_BITS > 16) $fatal(1, "MAX_BITS must be 1..16");
    end
    // synthesis translate_on
endmodule
`default_nettype wire
