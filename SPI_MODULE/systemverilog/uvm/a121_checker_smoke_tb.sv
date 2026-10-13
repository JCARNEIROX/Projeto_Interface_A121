// Smoke das assertions IMEDIATAS com o TB existente. Nao executa UVM nem SVA.
module a121_checker_smoke_tb;
    timeunit 1ns; timeprecision 1ps;
    parameter integer HALF_PERIOD_CYCLES=4;
    parameter integer STARTUP_CYCLES=5;
    parameter integer CHECK_HALF=HALF_PERIOD_CYCLES;
    a121_spi_master_tb #(.HALF_PERIOD_CYCLES(HALF_PERIOD_CYCLES),
                        .STARTUP_CYCLES(STARTUP_CYCLES)) bench();
    a121_spi_assertions #(.HALF_PERIOD_CYCLES(CHECK_HALF),
        .STARTUP_CYCLES(STARTUP_CYCLES),.CLK_PERIOD(10ns)) checks (
        .clk(bench.clk),.rst_n(bench.rst_n),.enable_req(bench.enable_req),
        .a121_enable(bench.a121_enable),.sensor_ready(bench.sensor_ready),
        .a121_interrupt(bench.a121_interrupt),.irq_level(bench.irq_level),
        .tx_valid(bench.tx_valid),.tx_ready(bench.tx_ready),
        .rx_valid(bench.rx_valid),.rx_ready(bench.rx_ready),.rx_data(bench.rx_data),
        .a121_ss_n(bench.a121_ss_n),.a121_sck(bench.a121_sck),.a121_mosi(bench.a121_mosi)
    );
    initial $display("CHECKER SMOKE: assertions imediatas; UVM/SVA concorrente NAO executados");
endmodule
