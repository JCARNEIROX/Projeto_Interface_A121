// Interface compartilhada: driver altera entradas na descida de clk.
// Monitor le handshakes na subida e pinos apos as atualizacoes NBA do DUT.
interface a121_spi_if(input logic clk);
    timeunit 1ns; timeprecision 1ps;
    logic rst_n = 0, enable_req = 0, a121_interrupt = 0;
    logic tx_valid = 0, tx_last = 1, rx_ready = 0;
    logic [15:0] tx_data = 0;
    logic a121_miso = 0;
    wire a121_enable, irq_level, sensor_ready, tx_ready, rx_valid;
    wire [15:0] rx_data;
    wire a121_ss_n, a121_sck, a121_mosi;
endinterface
