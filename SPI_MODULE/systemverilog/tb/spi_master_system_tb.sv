`timescale 1ns/1ps
`default_nettype none

module spi_master_system_tb;
    parameter integer N_SLAVES = 4;
    parameter integer MAX_BITS = 16;
    logic clk = 0;
    always #5 clk = ~clk;
    logic rst_n = 0, cmd_valid = 0, rsp_ready = 0;
    logic [39:0] cmd_data = 0;
    wire cmd_ready, rsp_valid, rsp_error, sclk, mosi;
    wire [15:0] rsp_data;
    wire [N_SLAVES-1:0] cs;
    logic miso = 0;
    spi_master_system_sv #(.N_SLAVES(N_SLAVES), .MAX_BITS(MAX_BITS)) dut (.*);

    // Independent peripheral/scoreboard: observes physical SPI pins only.
    // MISO changes 1 ns AFTER the shift edge, never at the sampling edge.
    bit monitoring = 0;
    logic [15:0] expected_tx, peripheral_tx;
    logic [1:0] mode;
    integer width_bits, samples, edges, divider;
    integer total_edges = 0, assertions_cs = 0, words = 0, errors = 0;
    integer modes_hit [0:3];
    time previous_edge, last_edge, selected_at;
    logic [N_SLAVES-1:0] expected_cs;
    bit check_release = 0;
    logic [31:0] rng = 32'h121abcde;

    task automatic check(input bit ok, input string message);
        if (!ok) $fatal(1, "%s (time=%0t)", message, $time);
    endtask

    function automatic [39:0] command(
        input logic [15:0] data, input integer n, input integer div,
        input logic [1:0] spi_mode, input integer slave,
        input bit hold, input bit daisy
    );
        command = {2'b00, hold, daisy, 2'(slave), spi_mode, 8'(div), 8'(n), data};
    endfunction

    always @(cs) begin
        if (rst_n) begin
            if (cs != {N_SLAVES{1'b1}}) begin
                assertions_cs++;
                selected_at = $time;
            end else if (check_release) begin
                check($time - last_edge >= divider * 10, "CS hold too short");
            end
        end
    end

    always @(sclk) begin
        if (rst_n && cs != {N_SLAVES{1'b1}}) begin
            total_edges++;
            if (monitoring) begin
                edges++;
                if (edges > 1)
                    check($time - previous_edge == divider * 10, "wrong SCLK half-period");
                else
                    check($time - selected_at >= divider * 10, "CS setup too short");
                previous_edge = $time;
                last_edge = $time;
                check_release = 1;
                check(cs === expected_cs, "wrong/slipped slave selection");
                // On a sampling edge, inspect MOSI after DUT nonblocking updates.
                if ((sclk != mode[1]) == !mode[0]) begin
                    #1;
                    check(samples < width_bits, "extra sampling edge");
                    check(mosi === expected_tx[width_bits - 1 - samples], "MOSI mismatch");
                    samples++;
                end else begin
                    #1;
                    if (samples < width_bits)
                        miso = peripheral_tx[width_bits - 1 - samples];
                end
            end
        end
    end

    task automatic reset_core;
        @(negedge clk);
        monitoring = 0;
        check_release = 0;
        rst_n = 0;
        cmd_valid = 0;
        rsp_ready = 0;
        cmd_data = 0;
        repeat (2) @(negedge clk);
        check(cs === {N_SLAVES{1'b1}} && sclk === 0 && mosi === 0, "reset pins");
        check(!rsp_valid && !cmd_ready, "reset handshake");
        rst_n = 1;
        @(negedge clk);
        check(cmd_ready && !rsp_valid, "reset recovery");
    endtask

    task automatic transfer(
        input logic [15:0] tx, input logic [15:0] rx,
        input integer n, input integer div, input logic [1:0] spi_mode,
        input integer slave, input bit hold, input bit daisy, input integer stall,
        input bit ready_early = 0
    );
        logic [15:0] masked_rx;
        logic [N_SLAVES-1:0] completed_cs;
        integer old_edges;
        @(negedge clk);
        while (!cmd_ready) @(negedge clk);
        monitoring = 1;
        expected_tx = tx;
        peripheral_tx = rx;
        width_bits = n;
        divider = (div == 0) ? 1 : div;
        mode = spi_mode;
        expected_cs = '1;
        expected_cs[daisy ? 0 : slave] = 0;
        samples = 0;
        edges = 0;
        miso = rx[n-1];
        cmd_data = command(tx, n, div, spi_mode, slave, hold, daisy);
        cmd_valid = 1;
        rsp_ready = ready_early;
        @(posedge clk);
        check(cmd_ready, "command not accepted");
        @(negedge clk);
        cmd_valid = 0;
        // Legal producer behavior: fields may immediately change after acceptance.
        cmd_data = ~cmd_data;
        while (!rsp_valid) begin
            check(!cmd_ready, "accepted work while busy");
            @(negedge clk);
        end
        masked_rx = rx & (16'hffff >> (16-n));
        check(!rsp_error && rsp_data === masked_rx, "RX/result mismatch");
        check(samples == n && edges == 2*n, "incorrect number of SPI edges");
        check(sclk === spi_mode[1], "SCLK did not return to CPOL");
        completed_cs = hold ? expected_cs : {N_SLAVES{1'b1}};
        check(cs === completed_cs, "incorrect CS at completion");
        old_edges = total_edges;
        // Present another command under backpressure: it must not be accepted.
        if (!ready_early) begin
            cmd_valid = 1;
            repeat (stall + 1) begin
                @(negedge clk);
                check(rsp_valid && !rsp_error && rsp_data === masked_rx, "response changed under backpressure");
                check(!cmd_ready && cs === completed_cs, "backpressure/control violation");
                check(total_edges == old_edges, "clock activity after completion");
            end
        end
        cmd_valid = 0;
        rsp_ready = 1;
        @(negedge clk);
        rsp_ready = 0;
        check(!rsp_valid && cmd_ready, "response not retired");
        words++;
        modes_hit[spi_mode]++;
        monitoring = 0;
    endtask

    task automatic rejected(input logic [39:0] bad_command);
        logic [N_SLAVES-1:0] saved_cs;
        logic saved_clock, saved_mosi;
        integer saved_edges;
        @(negedge clk);
        check(cmd_ready, "error command needs idle");
        saved_cs = cs;
        saved_clock = sclk;
        saved_mosi = mosi;
        saved_edges = total_edges;
        cmd_data = bad_command;
        cmd_valid = 1;
        @(negedge clk);
        cmd_valid = 0;
        check(rsp_valid && rsp_error && rsp_data === 0, "invalid command was not rejected");
        repeat (3) begin
            @(negedge clk);
            check(rsp_valid && rsp_error && !cmd_ready, "error response not held");
            check(cs === saved_cs && sclk === saved_clock && mosi === saved_mosi, "invalid command changed pins");
            check(total_edges == saved_edges, "invalid command generated clocks");
        end
        rsp_ready = 1;
        @(negedge clk);
        rsp_ready = 0;
        errors++;
    endtask

    integer m, n, d, k, before_cs, before_edges;
    initial begin
        if ($test$plusargs("waves")) begin
            $dumpfile("spi_master_system_sv.vcd");
            $dumpvars(0, spi_master_system_tb);
        end
        for (m=0; m<4; m++) modes_hit[m] = 0;
        reset_core();
        // All four SPI modes, every supported width, zero/minimum/odd dividers.
        for (m=0; m<4; m++)
            for (n=1; n<=MAX_BITS; n++)
                for (d=0; d<=3; d++) begin
                    rng = rng * 32'd1664525 + 32'd1013904223;
                    transfer(rng[15:0], rng[31:16], n, d, 2'(m),
                             n % N_SLAVES, 0, 0, n % 4);
                end
        for (m=0; m<4; m++)
            transfer(16'ha55a, 16'h81c3, MAX_BITS, 255, 2'(m), 0, 0, 0, 2);
        transfer(0, 16'hffff, MAX_BITS, 7, 0, 0, 0, 0, 0);
        transfer(16'hffff, 0, MAX_BITS, 7, 0, 0, 0, 0, 0);
        for (m=0; m<4; m++)
            transfer(16'hfc81, 16'h713b, MAX_BITS, 1, 2'(m), 0, 0, 0, 0, 1);

        // Held CS across words, stalls and all modes. Last word releases CS.
        for (m=0; m<4; m++) begin
            before_cs = assertions_cs;
            for (k=0; k<4; k++)
                transfer(16'h8001 ^ 16'(k), 16'hc123 ^ 16'(k), MAX_BITS,
                         1, 2'(m), N_SLAVES-1, k!=3, 0, 3);
            check(assertions_cs == before_cs + 1, "CS pulsed between held words");
        end
        // Daisy routing uses CS0; physical cascade is external to this core.
        before_cs = assertions_cs;
        transfer(16'h1234, 16'h4321, MAX_BITS, 2, 0, 3, 1, 1, 0);
        transfer(16'habcd, 16'h9876, MAX_BITS, 2, 0, 3, 0, 1, 0);
        check(assertions_cs == before_cs + 1, "daisy CS discontinuity");

        rejected(command(0, 0, 1, 0, 0, 0, 0));
        rejected(command(0, MAX_BITS+1, 1, 0, 0, 0, 0));
        rejected(command(0, 1, 1, 0, 0, 0, 0) | (40'b1 << 38));
        if (N_SLAVES < 4) rejected(command(0, 1, 1, 0, N_SLAVES, 0, 0));
        transfer(0, 0, MAX_BITS, 2, 0, 0, 1, 0, 0);
        rejected(command(0, 1, 2, 1, 0, 0, 0)); // CPHA
        rejected(command(0, 1, 2, 2, 0, 0, 0)); // CPOL
        rejected(command(0, 1, 3, 0, 0, 0, 0)); // divider
        rejected(command(0, 1, 2, 0, 0, 0, 1)); // topology
        if (N_SLAVES > 1) rejected(command(0, 1, 2, 0, 1, 0, 0));
        transfer(0, 0, MAX_BITS, 2, 0, 0, 0, 0, 0);

        // A121 ID wire-format fixture, NOT a model of the sensor firmware.
        if (MAX_BITS == 16) begin
            before_cs = assertions_cs;
            before_edges = total_edges;
            transfer(16'h3000, 0, 16, 2, 0, 0, 1, 0, 2);
            transfer(0, 0, 16, 2, 0, 0, 1, 0, 4);
            transfer(0, 16'h1210, 16, 2, 0, 0, 0, 0, 1);
            check(assertions_cs == before_cs+1 && total_edges == before_edges+96,
                  "A121 ID must use one CS interval and 48 SCLK cycles");
        end

        // Reset in flight, with a pending response, and with held CS.
        @(negedge clk);
        cmd_data = command(0, MAX_BITS, 4, 0, 0, 1, 0);
        cmd_valid = 1;
        @(negedge clk); cmd_valid = 0;
        wait(sclk == 1);
        reset_core();
        repeat (8) @(negedge clk);
        check(!rsp_valid, "stale response after aborted transfer");
        @(negedge clk);
        cmd_data = command(0, MAX_BITS, 1, 0, 0, 0, 0);
        cmd_valid = 1;
        @(negedge clk); cmd_valid = 0;
        wait(rsp_valid);
        reset_core();
        transfer(0, 0, MAX_BITS, 1, 0, 0, 1, 0, 0);
        reset_core();
        transfer(16'h8123, 16'h9a51, MAX_BITS, 1, 0, 0, 0, 0, 0);
        for (m=0; m<4; m++) check(modes_hit[m] > 0, "mode coverage missing");
        $display("PASS: N_SLAVES=%0d MAX_BITS=%0d words=%0d rejected=%0d modes=%0d/%0d/%0d/%0d",
                 N_SLAVES, MAX_BITS, words, errors,
                 modes_hit[0], modes_hit[1], modes_hit[2], modes_hit[3]);
        $finish;
    end
    initial begin
        #20000000;
        $fatal(1, "global timeout");
    end
endmodule
`default_nettype wire
