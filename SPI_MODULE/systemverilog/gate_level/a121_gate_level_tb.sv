// TB dirigido para a netlist: entradas na descida, respostas observadas
// na meia fase seguinte a atualizacao dos registradores. Config gerada pelo runner.
`timescale 1ns/1ps
`default_nettype none
`include "gate_level_config.svh"

module a121_gate_level_tb;
    localparam real CLK_NS = `GLS_CLK_NS;
    localparam integer HALF = `GLS_HALF;
    localparam integer STARTUP = `GLS_STARTUP;
    localparam real DRIVE_NS = `GLS_DRIVE_NS;
    logic clk=0;
    always #(CLK_NS/2.0) clk=~clk;
    logic rst_n=0, enable_req=0, a121_interrupt=0;
    logic tx_valid=0, tx_last=1, rx_ready=0;
    logic [15:0] tx_data=0;
    logic a121_miso=0;
    wire a121_enable, irq_level, sensor_ready, tx_ready, rx_valid;
    wire [15:0] rx_data;
    wire a121_ss_n, a121_sck, a121_mosi;
    `GLS_DUT_MODULE dut (.*); // Parametros ja fixados durante a sintese.

    bit monitoring=0;
    logic [15:0] expected_tx, synthetic_rx, observed_tx, observed_rx;
    integer samples=0, edges=0, words=0, ss_assertions=0;
    integer before_ss;
    logic [31:0] rng=32'h1210abcd;

    task automatic check(input bit condition, input string msg);
        if (!condition) $fatal(1,"GLS_FAIL: %s at t=%0t",msg,$time);
    endtask

    // Ponto de estimulo/observacao afastado da subida de clk.
    task automatic tick;
        @(negedge clk); #(DRIVE_NS);
    endtask

    always @(negedge a121_ss_n)
        if (rst_n && enable_req) ss_assertions++;

    // Reconstrucao independente nos pinos fisicos. Nao se exige igualdade
    // exata de meios periodos: atrasos diferentes de subida/descida geram skew.
    always @(a121_sck) if (monitoring && rst_n && enable_req) begin
        check(a121_ss_n===0,"SCK com SS inativo");
        edges++;
        if (a121_sck===1) begin
            check(samples<16,"mais de 16 bits SPI");
            check(a121_mosi===expected_tx[15-samples],"bit MOSI incorreto");
            observed_tx={observed_tx[14:0],a121_mosi};
            observed_rx={observed_rx[14:0],a121_miso};
            if ($test$plusargs("bits"))
                $display("[BIT] t=%0t word=%0d bit[%0d] MOSI=%b MISO=%b",
                         $time,words+1,15-samples,a121_mosi,a121_miso);
            samples++;
        end else if (a121_sck===0 && samples<16) begin
            // Atraso sintetico do escravo contado da descida fisica de SCK.
            #(DRIVE_NS); a121_miso=synthetic_rx[15-samples];
        end
    end

    task automatic power_on;
        bit ready_seen;
        tick(); enable_req=1;
        ready_seen=0;
        for (integer n=0;n<STARTUP+16 && !ready_seen;n++) begin
            tick();
            if (sensor_ready===1) ready_seen=1;
            else check(a121_ss_n===1 && a121_sck===0,"SPI durante partida");
        end
        check(ready_seen,"timeout sensor_ready (conferir STARTUP no manifest)");
        check(tx_ready===1 && a121_enable===1,"interface nao pronta apos partida");
    endtask

    task automatic transfer(input logic [15:0] tx, input logic [15:0] rx,
                            input bit last=1, input integer stalls=0,
                            input bit early_ready=0);
        bit accepted, response_seen;
        tick();
        check(tx_ready===1,"mestre nao pronto antes da palavra");
        expected_tx=tx; synthetic_rx=rx;
        observed_tx=0; observed_rx=0; samples=0; edges=0; monitoring=1;
        a121_miso=rx[15]; tx_data=tx; tx_last=last;
        tx_valid=1; rx_ready=early_ready;
        accepted=0;
        for (integer n=0;n<16 && !accepted;n++) begin
            @(posedge clk);
            if (tx_ready===1) accepted=1;
        end
        check(accepted,"timeout handshake TX");
        tick(); tx_valid=0; tx_data=~tx; tx_last=~last;
        response_seen=0;
        // rx_valid pode mudar com glitches durante a propagacao combinacional;
        // somente o valor estabilizado no tick conta como resposta disponivel.
        for (integer n=0;n<36*HALF+64 && !response_seen;n++) begin
            if (rx_valid===1) response_seen=1;
            else tick();
        end
        check(response_seen,"timeout RX");
        check(samples==16 && edges==32,"quantidade de bordas SPI incorreta");
        check(observed_tx===tx && observed_rx===rx && rx_data===rx,"dados full-duplex incorretos");
        check(a121_sck===0 && a121_ss_n===last,"SCK/SS incorretos na resposta");
        if (!early_ready) begin
            repeat (stalls) begin
                tick();
                check(rx_valid===1 && rx_data===rx,"resposta mudou durante espera");
                check(tx_ready===0 && a121_sck===0 && edges==32 && a121_ss_n===last,
                      "interface mudou durante resposta pendente");
            end
            rx_ready=1;
        end
        tick(); rx_ready=0;
        check(rx_valid===0 && tx_ready===1,"resposta nao consumida");
        monitoring=0; words++;
        $display("[WORD] t=%0t word=%0d TX=%04h RX=%04h last=%b OK",
                 $time,words,observed_tx,rx_data,last);
    endtask

    initial begin : stimulus
        logic [15:0] patterns [0:5];
        $timeformat(-9,3," ns",0);
        patterns[0]=16'h0000; patterns[1]=16'hffff;
        patterns[2]=16'haaaa; patterns[3]=16'h5555;
        patterns[4]=16'h8001; patterns[5]=16'h1234;
        if ($test$plusargs("waves")) begin
            $dumpfile("gate_level.vcd"); $dumpvars(0,a121_gate_level_tb);
        end
        // Reset mantido por varias subidas; propagacao estabilizada ao observar.
        repeat (4) tick();
        check(a121_enable===0 && a121_ss_n===1 && a121_sck===0,"repouso no reset");
        check(tx_ready===0 && rx_valid===0 && rx_data===0 && irq_level===0,"status no reset");
        rst_n=1;
        power_on();
        tick(); a121_interrupt=1;
        repeat (4) tick(); check(irq_level===1,"IRQ alto nao sincronizado");
        a121_interrupt=0;
        repeat (4) tick(); check(irq_level===0,"IRQ baixo nao sincronizado");

        before_ss=ss_assertions;
        transfer(16'h3000,0,0,3);
        transfer(0,0,0,5);
        transfer(0,16'h1210,1,2);
        check(ss_assertions==before_ss+1,"SS interrompido entre palavras do ID");
        for (integer k=0;k<6;k++) transfer(patterns[k],patterns[(k+1)%6],1,k);
        for (integer k=0;k<16;k++) begin
            rng=rng*32'd1664525+32'd1013904223;
            transfer(rng[15:0],rng[31:16],1,k%6);
        end
        transfer(16'hc3a5,16'h8137,1,0,1);
        check(words==26,"regressao incompleta");
        $display("GLS_PASS: half=%0d startup=%0d clk_ns=%0.3f words=%0d",
                 HALF,STARTUP,CLK_NS,words);
        $finish;
    end

    initial begin : annotation
`ifdef GLS_USE_SDF
        $display("SDF_REQUEST: file=%s scope=a121_gate_level_tb.dut column=MAXIMUM",`GLS_SDF_FILE);
        $sdf_annotate(`GLS_SDF_FILE,dut,,"sdf_annotation.log","MAXIMUM");
`else
        $display("GLS_FUNCTIONAL: netlist sem anotacao de SDF");
`endif
    end
    initial begin
        #(CLK_NS*(STARTUP+20000));
        $fatal(1,"GLS_FAIL: timeout global");
    end
endmodule
`default_nettype wire
