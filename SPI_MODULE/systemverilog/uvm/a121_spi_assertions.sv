// SVA verifica contratos por ciclo; assertions imediatas verificam bordas nos pinos.
// Nenhuma referencia hierarquica aos registradores internos do DUT.
module a121_spi_assertions #(
    parameter int HALF_PERIOD_CYCLES=4,
    parameter int STARTUP_CYCLES=5,
    parameter time CLK_PERIOD=20ns
)(
    input logic clk, rst_n, enable_req,
    input logic a121_enable, sensor_ready, a121_interrupt, irq_level,
    input logic tx_valid, tx_ready, rx_valid, rx_ready,
    input logic [15:0] rx_data,
    input logic a121_ss_n, a121_sck, a121_mosi
);
    timeunit 1ns; timeprecision 1ps;
    function automatic void fail(string id, string msg);
`ifdef A121_CHECKER_STANDALONE
        $fatal(1,"%s: %s at %0t",id,msg,$time);
`else
        uvm_pkg::uvm_report_error(id,msg);
`endif
    endfunction

    // A macro abaixo existe somente para o smoke local em Icarus.
    // O ambiente UVM NAO a define: todas as propriedades ficam habilitadas.
`ifndef A121_NO_SVA
    ap_reset: assert property (@(posedge clk)
        (!rst_n || !enable_req) |=>
        (!a121_enable && a121_ss_n && !a121_sck && !a121_mosi && rx_data==0))
        else fail("SVA_RESET","Saidas nao voltaram ao repouso apos reset/disable sincrono");

    ap_mask: assert property (@(posedge clk)
        !sensor_ready |-> (!tx_ready && !rx_valid && !irq_level))
        else fail("SVA_MASK","Interface ativa antes de sensor_ready");

    ap_startup: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        $rose(a121_enable) |-> !sensor_ready[*STARTUP_CYCLES] ##1 sensor_ready)
        else fail("SVA_STARTUP","Contagem da espera inicial incorreta");

    ap_exclusion: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        !(tx_ready && rx_valid))
        else fail("SVA_BUSY","TX pronto com resposta pendente");

    ap_idle_clock: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (a121_ss_n || rx_valid) |-> !a121_sck)
        else fail("SVA_IDLE","SCK alto em repouso/resposta");

    ap_rx_hold: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (rx_valid && !rx_ready) |=>
        (rx_valid && $stable(rx_data) && $stable(a121_ss_n) && !a121_sck && !tx_ready))
        else fail("SVA_HOLD","Resposta/pinos mudaram sob backpressure");

    ap_consume: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (rx_valid && rx_ready) |=> !rx_valid)
        else fail("SVA_CONSUME","Resposta nao retirada apos consumo");

    ap_accept_busy: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (tx_valid && tx_ready) |=> !tx_ready)
        else fail("SVA_ACCEPT","Novo comando permitido enquanto ocupado");

    ap_completion: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (tx_valid && tx_ready) |-> ##[1:36*HALF_PERIOD_CYCLES+6] rx_valid)
        else fail("SVA_TIMEOUT","Palavra aceita nao produziu resposta no limite");

    ap_irq: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (sensor_ready && $past(sensor_ready,2)) |-> (irq_level==$past(a121_interrupt,2)))
        else fail("SVA_IRQ","IRQ diverge da sincronizacao de dois estagios");

    ap_known: assert property (@(posedge clk) disable iff (!rst_n || !enable_req)
        !$isunknown({a121_enable,sensor_ready,irq_level,tx_ready,rx_valid,
                     rx_data,a121_ss_n,a121_sck,a121_mosi}))
        else fail("SVA_X","Saida com X/Z");

    cp_transfer: cover property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (tx_valid && tx_ready) ##[1:36*HALF_PERIOD_CYCLES+6] (rx_valid && rx_ready));
    cp_backpressure: cover property (@(posedge clk) disable iff (!rst_n || !enable_req)
        (rx_valid && !rx_ready)[*5] ##1 (rx_valid && rx_ready));
`endif

    bit prev_sck=0, prev_ss=1, prev_mosi=0, have_edge=0;
    bit accepted_now;
    int word_edges=0;
    time selected_at=0, last_edge=0;
    always @(posedge clk) begin
        accepted_now=rst_n && enable_req && tx_valid && tx_ready;
        #1ps;
        if (!rst_n || !enable_req) begin
            word_edges=0; have_edge=0;
        end else begin
            if (accepted_now) word_edges=0;
            if (prev_ss && !a121_ss_n) selected_at=$time;
            if (prev_sck != a121_sck) begin
                assert (!a121_ss_n)
                    else fail("PIN_SS","Borda SCK com SS inativo");
                if (word_edges==0) begin
                    assert ($time-selected_at>=CLK_PERIOD*HALF_PERIOD_CYCLES)
                        else fail("PIN_SETUP","Setup de SS menor que meio periodo");
                end else begin
                    assert ($time-last_edge==CLK_PERIOD*HALF_PERIOD_CYCLES)
                        else fail("PIN_PERIOD","Meio periodo de SCK incorreto");
                end
                last_edge=$time; have_edge=1; word_edges++;
            end
            if (!prev_ss && a121_ss_n && have_edge) begin
                assert ($time-last_edge>=CLK_PERIOD*HALF_PERIOD_CYCLES)
                    else fail("PIN_HOLD","Hold de SS menor que meio periodo");
            end
            if (prev_mosi != a121_mosi) begin
                assert ((prev_sck && !a121_sck) || (word_edges==0 && !a121_sck))
                    else fail("PIN_MOSI","MOSI mudou fora da preparacao/descida de SCK");
            end
        end
        prev_sck=a121_sck; prev_ss=a121_ss_n; prev_mosi=a121_mosi;
    end
endmodule
