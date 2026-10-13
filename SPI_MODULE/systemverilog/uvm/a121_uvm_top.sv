module a121_uvm_top;
    timeunit 1ns; timeprecision 1ps;
    import uvm_pkg::*;
    import a121_uvm_pkg::*;
    parameter int HALF_PERIOD_CYCLES=4;
    parameter int STARTUP_CYCLES=5;
    localparam time CLK_PERIOD=20ns; // 50 MHz, conforme o plano
    bit clk=0;
    always #(CLK_PERIOD/2) clk=~clk;
    a121_spi_if bus(clk);
    a121_spi_master #(.HALF_PERIOD_CYCLES(HALF_PERIOD_CYCLES),
                     .STARTUP_CYCLES(STARTUP_CYCLES)) dut (
        .clk(clk), .rst_n(bus.rst_n), .enable_req(bus.enable_req),
        .a121_interrupt(bus.a121_interrupt), .a121_miso(bus.a121_miso),
        .tx_valid(bus.tx_valid), .tx_data(bus.tx_data), .tx_last(bus.tx_last),
        .rx_ready(bus.rx_ready), .a121_enable(bus.a121_enable),
        .irq_level(bus.irq_level), .sensor_ready(bus.sensor_ready),
        .tx_ready(bus.tx_ready), .rx_valid(bus.rx_valid), .rx_data(bus.rx_data),
        .a121_ss_n(bus.a121_ss_n), .a121_sck(bus.a121_sck), .a121_mosi(bus.a121_mosi)
    );
    a121_spi_assertions #(.HALF_PERIOD_CYCLES(HALF_PERIOD_CYCLES),
        .STARTUP_CYCLES(STARTUP_CYCLES), .CLK_PERIOD(CLK_PERIOD)) checks (
        .clk(clk), .rst_n(bus.rst_n), .enable_req(bus.enable_req),
        .a121_enable(bus.a121_enable), .sensor_ready(bus.sensor_ready),
        .a121_interrupt(bus.a121_interrupt), .irq_level(bus.irq_level),
        .tx_valid(bus.tx_valid), .tx_ready(bus.tx_ready),
        .rx_valid(bus.rx_valid), .rx_ready(bus.rx_ready), .rx_data(bus.rx_data),
        .a121_ss_n(bus.a121_ss_n), .a121_sck(bus.a121_sck), .a121_mosi(bus.a121_mosi)
    );
    // Impede que o smoke reduzido seja confundido com uma execucao UVM completa.
`ifdef A121_NO_SVA
    initial $fatal(1,"A121_NO_SVA nao permitido no top UVM");
`endif
`ifdef A121_CHECKER_STANDALONE
    initial $fatal(1,"A121_CHECKER_STANDALONE nao permitido no top UVM");
`endif
    initial begin
        $timeformat(-9,3," ns",0);
        uvm_config_db#(virtual a121_spi_if)::set(null,"uvm_test_top.env.agent.*","vif",bus);
        if ($test$plusargs("waves")) begin
            $dumpfile("a121_uvm.vcd"); $dumpvars(0,a121_uvm_top);
        end
        run_test("a121_uvm_test");
    end
    initial begin #20ms; $fatal(1,"Timeout global UVM"); end
endmodule
