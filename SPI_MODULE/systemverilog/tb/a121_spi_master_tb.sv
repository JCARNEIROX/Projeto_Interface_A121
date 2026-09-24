`timescale 1ns/1ps
`default_nettype none

module a121_spi_master_tb;
    parameter integer HALF_PERIOD_CYCLES = 2;
    parameter integer STARTUP_CYCLES = 5;
    logic clk = 0;
    always #5 clk = ~clk;
    logic rst_n = 0, enable_req = 0, a121_interrupt = 0;
    wire a121_enable, irq_level, sensor_ready;
    logic tx_valid = 0, tx_last = 1, rx_ready = 0;
    logic [15:0] tx_data = 0;
    wire tx_ready, rx_valid;
    wire [15:0] rx_data;
    wire a121_ss_n, a121_sck, a121_mosi;
    logic a121_miso = 0;
    a121_spi_master #(.HALF_PERIOD_CYCLES(HALF_PERIOD_CYCLES),
                     .STARTUP_CYCLES(STARTUP_CYCLES)) dut (.*);

    bit monitoring = 0;
    bit check_hold = 0;
    logic [15:0] expected_tx, synthetic_rx;
    integer samples = 0, edges = 0, total_edges = 0, ss_assertions = 0;
    integer words = 0;
    time selected_at, previous_edge, last_edge;

    task automatic check(input bit condition, input string msg);
        if (!condition) $fatal(1, "%s at t=%0t", msg, $time);
    endtask

    always @(a121_ss_n) if (rst_n && enable_req) begin
        if (!a121_ss_n) begin
            ss_assertions++;
            selected_at = $time;
        end else if (check_hold) begin
            check($time - last_edge >= 10*HALF_PERIOD_CYCLES, "SS hold time");
        end
    end

    // Observe pins rather than internal state. Slave changes MISO after each
    // falling edge and master should sample at the following rising edge.
    always @(a121_sck) if (rst_n && enable_req && !a121_ss_n) begin
        total_edges++;
        if (monitoring) begin
            edges++;
            if (edges == 1)
                check($time - selected_at >= 10*HALF_PERIOD_CYCLES, "SS setup time");
            else
                check($time - previous_edge == 10*HALF_PERIOD_CYCLES, "SCK half-period");
            previous_edge = $time;
            last_edge = $time;
            check_hold = 1;
            if (a121_sck) begin
                #1;
                check(samples < 16, "extra rising edge");
                check(a121_mosi === expected_tx[15-samples], "MOSI bit order/value");
                samples++;
            end else begin
                #1;
                if (samples < 16) a121_miso = synthetic_rx[15-samples];
            end
        end
    end

    task automatic power_on;
        time enabled_at;
        @(negedge clk);
        enable_req = 1;
        @(posedge a121_enable);
        enabled_at = $time;
        check(!sensor_ready && a121_ss_n, "startup must block transfers");
        wait(sensor_ready);
        check($time-enabled_at >= 10*STARTUP_CYCLES, "startup wait too short");
        @(negedge clk);
        check(tx_ready && a121_enable, "ready after startup");
    endtask

    task automatic transfer(input logic [15:0] tx, input logic [15:0] rx,
                            input bit last, input integer stall,
                            input bit early_ready = 0);
        integer saved_edges;
        logic saved_ss;
        @(negedge clk);
        while (!tx_ready) @(negedge clk);
        expected_tx = tx;
        synthetic_rx = rx;
        samples = 0;
        edges = 0;
        monitoring = 1;
        a121_miso = rx[15];
        tx_data = tx;
        tx_last = last;
        tx_valid = 1;
        rx_ready = early_ready;
        @(posedge clk);
        check(tx_ready, "TX handshake");
        @(negedge clk);
        tx_valid = 0;
        tx_data = ~tx;  // input can change immediately after handshake
        tx_last = ~last;
        wait(rx_valid);
        #1;
        check(rx_data === rx, "RX mismatch");
        check(edges == 32 && samples == 16, "not exactly 16 SCK cycles");
        check(a121_sck === 0 && a121_ss_n === last, "SCK/SS after word");
        saved_edges = total_edges;
        saved_ss = a121_ss_n;
        if (!early_ready) begin
            repeat (stall+1) begin
                @(negedge clk);
                check(rx_valid && rx_data === rx, "response not held");
                check(!tx_ready && total_edges == saved_edges, "unexpected transfer while busy");
                check(a121_ss_n === saved_ss, "SS changed under backpressure");
            end
            rx_ready = 1;
            @(negedge clk);
            rx_ready = 0;
        end else begin
            @(posedge clk);
            @(negedge clk);
            rx_ready = 0;
        end
        check(tx_ready && !rx_valid,
              $sformatf("response retirement tx=%h early=%b tx_ready=%b rx_valid=%b",
                        tx, early_ready, tx_ready, rx_valid));
        words++;
        monitoring = 0;
    endtask

    integer before_ss, before_edges, k;
    logic [31:0] rng = 32'h1210abcd;
    initial begin
        if ($test$plusargs("waves")) begin
            $dumpfile("a121_spi_master.vcd");
            $dumpvars(0, a121_spi_master_tb);
        end
        repeat (3) @(negedge clk);
        check(!tx_ready && !sensor_ready && !irq_level, "disabled status");
        check(!a121_enable && a121_ss_n && !a121_sck, "disabled pins");
        tx_valid = 1;
        repeat (3) @(negedge clk);
        check(!tx_ready && a121_ss_n && !a121_sck, "disabled transfer guard");
        tx_valid = 0;
        rst_n = 1;
        power_on();

        // IRQ is a separate synchronized LEVEL. It does not trigger SPI.
        #2 a121_interrupt = 1;
        repeat (3) @(negedge clk);
        check(irq_level && a121_ss_n, "IRQ high did not synchronize");
        #2 a121_interrupt = 0;
        repeat (3) @(negedge clk);
        check(!irq_level, "IRQ low did not synchronize");

        // A121 ID fixture: 3000 0000 0000, response in third word.
        before_ss = ss_assertions;
        before_edges = total_edges;
        transfer(16'h3000, 0, 0, 3);
        transfer(16'h0000, 0, 0, 4);
        transfer(16'h0000, 16'h1210, 1, 2);
        check(ss_assertions == before_ss+1 && total_edges == before_edges+96,
              "ID transaction SS continuity/48 clocks");

        for (k=0; k<24; k++) begin
            rng = rng*32'd1664525 + 32'd1013904223;
            transfer(rng[15:0], rng[31:16], 1, k%4);
        end
        transfer(16'hffff, 16'h0000, 1, 0, 1);
        transfer(16'h0000, 16'hffff, 1, 2);

        // Lower ENABLE during a held session: abort, release SS, wait on restart.
        transfer(16'h5555, 16'haaaa, 0, 0);
        @(negedge clk); enable_req = 0; check_hold = 0;
        @(negedge clk);
        check(!a121_enable && a121_ss_n && !a121_sck && !tx_ready && !rx_valid,
              "disable did not abort held session");
        power_on();

        // Abort a transfer, then a stalled response, using ENABLE and reset.
        @(negedge clk); tx_data = 16'h1234; tx_last=1; tx_valid=1;
        @(negedge clk); tx_valid=0;
        wait(a121_sck);
        @(negedge clk); enable_req=0; check_hold=0;
        @(negedge clk);
        check(a121_ss_n && !a121_sck && !rx_valid, "disable mid-word");
        power_on();
        @(negedge clk); tx_data=16'h9876; tx_valid=1;
        @(negedge clk); tx_valid=0;
        wait(rx_valid);
        @(negedge clk); rst_n=0; enable_req=0; check_hold=0;
        @(negedge clk);
        check(!a121_enable && a121_ss_n && !rx_valid, "reset pending response");
        rst_n=1;
        power_on();
        transfer(16'hc3a5, 16'h8137, 1, 1);

        $display("PASS: A121 single-slave SPI half=%0d startup=%0d words=%0d",
                 HALF_PERIOD_CYCLES, STARTUP_CYCLES, words);
        $finish;
    end
    initial begin #2000000; $fatal(1, "A121 bench timeout"); end
endmodule
`default_nettype wire
