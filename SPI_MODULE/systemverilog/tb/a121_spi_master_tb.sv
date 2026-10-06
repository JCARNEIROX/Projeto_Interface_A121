// Testbench do a121_spi_master: SPI modo 0, palavras de 16 bits, MSB primeiro.
// Estimula envio de palavras, respostas sintéticas em MISO, INTERRUPT,
// habilitação/desabilitação, reset e espera do consumidor (rx_ready).
// Observa MOSI, SCK e SS; verifica ordem dos bits, temporização, dados recebidos,
// handshakes, partida, sincronização de IRQ e aborto de transferências.
// Registra bits e palavras no log e, com +waves, nas formas de onda (VCD).
// Simula o transporte SPI; não reproduz o funcionamento interno do sensor A121.
`timescale 1ns/1ps
`default_nettype none // Evitar criação implícita de nets, que pode mascarar erros de digitação.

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

    // Observabilidade do TB: estes sinais tambem aparecem no VCD.
    // word_id conta as chamadas de transfer(), nao os testes manuais de aborto.
    integer word_id = 0;
    integer bit_index = -1;
    logic [15:0] observed_mosi = 0, observed_miso = 0;
    bit log_bits = 1;

    task automatic check(input bit condition, input string msg); // Utilizada para checar condições e imprimir mensagens de erro
        if (!condition) $fatal(1, "%s at t=%0t", msg, $time);
    endtask

    // Monitoramento de SS: conta as transações e verifica o tempo de hold após a ultima borda de SCK.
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
                check(samples < 16, "extra rising edge");
                bit_index = 15-samples;
                // Captura na propria subida: tempo do log coincide com a onda.
                // Bits ainda nao observados ficam em X, em sua posicao original.
                observed_mosi[bit_index] = a121_mosi;
                observed_miso[bit_index] = a121_miso;
                if (log_bits)
                    $display("[BIT] t=%0t word=%0d bit[%0d] MOSI=%b MISO=%b | TX=%016b RX=%016b",
                             $time, word_id, bit_index, a121_mosi, a121_miso,
                             observed_mosi, observed_miso);
                #1;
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
        check($time-enabled_at >= 10*STARTUP_CYCLES, "startup wait too short"); // Calcula se teve o tempo de 2ms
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
        word_id++;
        bit_index = -1;
        observed_mosi = 'x;
        observed_miso = 'x;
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
        $display("[TX]  t=%0t word=%0d TX=0x%04h RX_esperado=0x%04h last=%b",
                 $time, word_id, tx, rx, last);
        @(negedge clk);
        tx_valid = 0;
        tx_data = ~tx;  // input can change immediately after handshake
        tx_last = ~last;
        wait(rx_valid);
        #1;
        check(observed_mosi === tx, "observed MOSI word mismatch");
        check(observed_miso === rx, "observed MISO word mismatch");
        check(rx_data === rx, "RX mismatch");
        check(edges == 32 && samples == 16, "not exactly 16 SCK cycles");
        check(a121_sck === 0 && a121_ss_n === last, "SCK/SS after word");
        $display("[RX]  t=%0t word=%0d MOSI=0x%04h MISO=0x%04h rx_data=0x%04h SS_n=%b OK",
                 $time, word_id, observed_mosi, observed_miso, rx_data, a121_ss_n);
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
        $display("[END] t=%0t word=%0d resposta consumida\n", $time, word_id);
        monitoring = 0;
        bit_index = -1;
    endtask

    integer before_ss, before_edges, k;
    logic [31:0] rng = 32'h1210abcd;
    initial begin
        $timeformat(-9, 0, " ns", 0);
        log_bits = !$test$plusargs("quiet_bits");
        $display("SPI modo 0, MSB first, 16 bits; half=%0d startup=%0d",
                 HALF_PERIOD_CYCLES, STARTUP_CYCLES);
        $display("[BIT]: subida de SCK; X = bit ainda nao observado; MISO sintetico do TB.\n");
        // Gera o arquivo VCD para visualização das formas de onda com GTKWave ou ModelSim.
        $dumpfile("a121_spi_master.vcd");
        $dumpvars(0, a121_spi_master_tb);
        // Inicializa as checkagens antes de chamar a task power_on() para que o DUT esteja em estado conhecido.
        repeat (3) @(negedge clk);
        check(!tx_ready && !sensor_ready && !irq_level, "disabled status");
        check(!a121_enable && a121_ss_n && !a121_sck, "disabled pins");
        tx_valid = 1;
        repeat (3) @(negedge clk);
        check(!tx_ready && a121_ss_n && !a121_sck, "disabled transfer guard");
        tx_valid = 0;
        rst_n = 1;
        power_on();

        #2 a121_interrupt = 1; // Simula a interrupcao do enviada do sensor A121
        repeat (3) @(negedge clk);
        check(irq_level && a121_ss_n, "IRQ high did not synchronize");
        #2 a121_interrupt = 0;
        repeat (3) @(negedge clk);
        check(!irq_level, "IRQ low did not synchronize");

        // A121 ID fixture: 3000 0000 0000, response in third word.
        $display("--- Leitura de ID sintetica: tres palavras com SS continuo ---");
        before_ss = ss_assertions;
        before_edges = total_edges;
        transfer(16'h3000, 0, 0, 3);
        transfer(16'h0000, 0, 0, 4);
        transfer(16'h0000, 16'h1210, 1, 2);
        check(ss_assertions == before_ss+1 && total_edges == before_edges+96,
              "ID transaction SS continuity/48 clocks"); // Checa se o SS se manteve baixo durante as tres palavras e se houve 48 bordas de SCK 
              //(3 palavras * 16 bits * 2 bordas/bit)

        $display("--- 24 palavras pseudoaleatorias ---");
        for (k=0; k<24; k++) begin
            rng = rng*32'd1664525 + 32'd1013904223;
            transfer(rng[15:0], rng[31:16], 1, k%4);
        end
        $display("--- Padroes extremos e consumidor pronto antecipadamente ---");
        transfer(16'hffff, 16'h0000, 1, 0, 1);
        transfer(16'h0000, 16'hffff, 1, 2);

        // Lower ENABLE during a held session: abort, release SS, wait on restart.
        $display("--- Desabilitacao com SS mantido ---");
        transfer(16'h5555, 16'haaaa, 0, 0);
        @(negedge clk); enable_req = 0; check_hold = 0;
        @(negedge clk);
        check(!a121_enable && a121_ss_n && !a121_sck && !tx_ready && !rx_valid,
              "disable did not abort held session");
        power_on();

        // Estes estimulos manuais nao usam transfer(): monitoring fica em zero.
        $display("--- Teste manual: aborto durante palavra (sem trace de bits) ---");
        @(negedge clk); tx_data = 16'h1234; tx_last=1; tx_valid=1;
        @(negedge clk); tx_valid=0;
        wait(a121_sck);
        @(negedge clk); enable_req=0; check_hold=0;
        @(negedge clk);
        check(a121_ss_n && !a121_sck && !rx_valid, "disable mid-word");
        power_on();

        $display("--- Teste manual: reset com resposta pendente (sem trace de bits) ---");
        @(negedge clk); tx_data=16'h9876; tx_valid=1;
        @(negedge clk); tx_valid=0;
        wait(rx_valid);
        @(negedge clk); rst_n=0; enable_req=0; check_hold=0;
        @(negedge clk);
        check(!a121_enable && a121_ss_n && !rx_valid, "reset pending response");
        rst_n=1;
        power_on();
        $display("--- Transferencia apos recuperacao ---");
        transfer(16'hc3a5, 16'h8137, 1, 1);

        $display("PASS: A121 single-slave SPI half=%0d startup=%0d words=%0d",
                 HALF_PERIOD_CYCLES, STARTUP_CYCLES, words);
        $finish;
    end
    initial begin #2000000; $fatal(1, "A121 bench timeout"); end
endmodule
`default_nettype wire // Restaurar o tipo de net padrão para evitar problemas em outros arquivos que não usam `default_nettype none`.
