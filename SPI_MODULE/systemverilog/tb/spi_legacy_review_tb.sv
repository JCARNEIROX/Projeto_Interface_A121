`timescale 1ns/1ps
// Directed reproductions against the UNMODIFIED original Verilog modules.
// PASS means the documented defect was reproduced, not that the old RTL is good.
module spi_legacy_review_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 0, cmd_valid = 0, rsp_ready = 0;
    reg [39:0] cmd_data = 0;
    wire cmd_ready, rsp_valid, sclk, mosi;
    wire [15:0] rsp_data;
    wire [3:0] cs;
    wire miso = 1'b0;
    integer rises = 0, falls = 0;
    reg [31:0] received = 0;
    spi_master_system dut (.*);

    always @(posedge sclk) if (!cs[0]) begin
        rises++;
        received = {received[30:0], mosi};
    end
    always @(negedge sclk) if (!cs[0]) falls++;

    task restart;
        @(negedge clk);
        reset=0; cmd_valid=0; rsp_ready=0; cmd_data=0;
        repeat(3) @(negedge clk);
        reset=1;
        @(negedge clk);
        rises=0; falls=0; received=0;
    endtask

    initial begin
        restart();
        // Data may legally change after the ready/valid accepting edge.
        cmd_data = {8'd0, 8'd2, 8'd16, 16'ha55a};
        cmd_valid=1;
        @(posedge clk);
        if (!cmd_ready) $fatal(1, "bad test setup");
        @(negedge clk);
        cmd_valid=0;
        cmd_data[15:0]=16'h5a5a;
        wait(rsp_valid);
        @(negedge clk);
        if (received[15:0] !== 16'h5a5a) $fatal(1, "late-capture issue not reproduced");
        $display("REPRODUCED: accepted A55A but MOSI sent %h", received[15:0]);

        restart();
        cmd_data = {8'd0, 8'd1, 8'd16, 16'ha55a};
        cmd_valid=1;
        @(negedge clk); cmd_valid=0;
        wait(rsp_valid);
        @(negedge clk);
        if (rises == 16 && falls == 16) $fatal(1, "extra-clock issue not reproduced");
        $display("REPRODUCED: divider=1, rises=%0d falls=%0d (expected 16/16)", rises, falls);

        restart();
        // No command is valid, yet raw hold_cs controls the physical bus.
        cmd_data[37]=1;
        #1;
        if (cs !== 4'b1110) $fatal(1, "live-hold issue not reproduced");
        $display("REPRODUCED: CS asserted with cmd_valid=0, before any handshake");
        $display("PASS: three legacy defects reproduced");
        $finish;
    end
    initial begin #100000; $fatal(1, "legacy reproduction timeout"); end
endmodule
