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

package a121_uvm_pkg;
    timeunit 1ns; timeprecision 1ps;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    // ---- a121_items.svh ----
// Cada item descreve uma acao do controlador e/ou uma resposta sintetica SPI.
typedef enum {RESET, POWER_ON, WORD, IRQ, ABORT_CASE} a121_op_t;
typedef enum {NO_ABORT, AT_STARTUP, MID_WORD, AT_RESPONSE, HELD_SS} a121_abort_t;
typedef enum {ACCEPTED, COMPLETED, CONSUMED, CANCELLED} a121_event_t;

class a121_item extends uvm_sequence_item;
    `uvm_object_utils(a121_item)
    rand bit [15:0] tx, slave_rx;
    rand bit last;
    rand int unsigned stall_cycles;
    constraint c_stall { stall_cycles inside {[0:8]}; }
    a121_op_t op = WORD;
    a121_abort_t abort_at = NO_ABORT;
    bit early_ready = 0, use_reset = 0, irq_value = 0, offer_next = 0;
    function new(string name="a121_item"); super.new(name); endfunction
endclass

// Somente valores observados na interface; nenhum estado interno do DUT.
class a121_observation extends uvm_sequence_item;
    `uvm_object_utils(a121_observation)
    a121_event_t kind;
    logic [15:0] tx, mosi, miso, rx;
    logic last, ss_n;
    int unsigned word_id, rises, falls, stalls;
    function new(string name="a121_observation"); super.new(name); endfunction
endclass

    // ---- a121_driver.svh ----
class a121_driver extends uvm_driver #(a121_item);
    `uvm_component_utils(a121_driver)
    virtual a121_spi_if vif;
    localparam int MAX_WAIT = 200100;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual a121_spi_if)::get(this,"","vif",vif))
            `uvm_fatal("NOVIF","Interface nao configurada")
    endfunction

    task wait_ready();
        for (int n=0; n<MAX_WAIT; n++) begin
            @(negedge vif.clk);
            if (vif.sensor_ready === 1'b1) return;
        end
        `uvm_fatal("TIMEOUT","sensor_ready nao chegou")
    endtask

    // Chamado em negedge clk: reset do DUT e sincrono, checado na subida seguinte.
    task cancel(bit use_reset);
        vif.tx_valid=0; vif.rx_ready=0;
        if (use_reset) vif.rst_n=0;
        else vif.enable_req=0;
        repeat (2) @(negedge vif.clk);
        vif.enable_req=0; vif.rst_n=1; vif.a121_miso=0;
        repeat (2) @(negedge vif.clk);
    endtask

    task send_word(a121_item tr, bit already_offered=0);
        bit accepted, prev_sck, got_response;
        int samples, next_bit;
        if (!already_offered) @(negedge vif.clk);
        vif.tx_data=tr.tx; vif.tx_last=tr.last; vif.tx_valid=1;
        vif.rx_ready=tr.early_ready; vif.a121_miso=tr.slave_rx[15];
        accepted=0;
        for (int n=0; n<MAX_WAIT; n++) begin
            @(posedge vif.clk);
            if (vif.tx_ready === 1'b1) begin accepted=1; break; end
        end
        if (!accepted) `uvm_fatal("TIMEOUT","TX nao aceito")
        `uvm_info("TX",$sformatf("TX=%04h MISO_programado=%04h last=%b stall=%0d",
                                  tr.tx,tr.slave_rx,tr.last,tr.stall_cycles),UVM_MEDIUM)
        @(negedge vif.clk);
        vif.tx_valid=tr.offer_next;
        // Prova que os campos foram guardados no handshake.
        vif.tx_data=~tr.tx; vif.tx_last=tr.offer_next ? 1'b1 : ~tr.last;
        prev_sck=0; samples=0; next_bit=14; got_response=0;
        for (int n=0; n<MAX_WAIT; n++) begin
            // Escravo modo 0: prepara MISO apos cada descida de SCK.
            // Saidas do DUT mudam na subida de clk; aqui ha meio clk de margem.
            if (!prev_sck && vif.a121_sck) samples++;
            if (prev_sck && !vif.a121_sck && next_bit>=0) begin
                vif.a121_miso=tr.slave_rx[next_bit]; next_bit--;
            end
            prev_sck=vif.a121_sck;
            if (tr.abort_at==MID_WORD && samples==5) begin cancel(tr.use_reset); return; end
            if (vif.rx_valid === 1'b1) begin got_response=1; break; end
            @(negedge vif.clk);
        end
        if (!got_response) `uvm_fatal("TIMEOUT","RX nao chegou")
        if (tr.abort_at==AT_RESPONSE) begin
            // Uma subida adicional permite observar a resposta antes do aborto.
            @(negedge vif.clk); cancel(tr.use_reset); return;
        end
        if (!tr.early_ready) begin
            repeat (tr.stall_cycles) @(negedge vif.clk);
            vif.rx_ready=1;
        end
        @(negedge vif.clk);
        vif.rx_ready=0;
        if (tr.abort_at==HELD_SS) cancel(tr.use_reset);
    endtask

    task run_phase(uvm_phase phase);
        a121_item queued;
        forever begin
            seq_item_port.get_next_item(req);
            case (req.op)
                RESET: begin
                    @(negedge vif.clk);
                    vif.rst_n=0; vif.enable_req=0; vif.tx_valid=0;
                    vif.rx_ready=0; vif.a121_miso=0; vif.a121_interrupt=0;
                    repeat (3) @(negedge vif.clk);
                    vif.rst_n=1;
                    repeat (3) @(negedge vif.clk);
                end
                POWER_ON: begin
                    @(negedge vif.clk); vif.enable_req=1;
                    // IRQ durante a partida; o checker exige mascaramento.
                    #3ns; vif.a121_interrupt=1;
                end
                WORD: begin
                    send_word(req);
                    if (req.offer_next) begin
                        // Segundo comando ja estava valido durante a ocupacao.
                        queued=a121_item::type_id::create("queued");
                        queued.tx=~req.tx; queued.slave_rx=~req.slave_rx; queued.last=1;
                        send_word(queued,1);
                    end
                end
                IRQ: begin
                    @(negedge vif.clk); #3ns;
                    vif.a121_interrupt=req.irq_value;
                    repeat (4) @(negedge vif.clk);
                end
                ABORT_CASE: begin
                    @(negedge vif.clk); vif.enable_req=0;
                    repeat (2) @(negedge vif.clk);
                    vif.enable_req=1;
                    if (req.abort_at==AT_STARTUP) begin
                        @(negedge vif.clk); cancel(req.use_reset);
                    end else begin
                        wait_ready(); send_word(req);
                    end
                    @(negedge vif.clk); vif.enable_req=1;
                    wait_ready();
                end
                default: `uvm_fatal("OP","Operacao desconhecida")
            endcase
            seq_item_port.item_done();
        end
    endtask
endclass

    // ---- a121_monitor.svh ----
class a121_monitor extends uvm_monitor;
    `uvm_component_utils(a121_monitor)
    virtual a121_spi_if vif;
    uvm_analysis_port #(a121_observation) ap;
    a121_observation current_word;
    bit pending=0, response_seen=0, prev_sck=0, prev_ss=1;
    int unsigned next_id=0;
    function new(string name, uvm_component parent);
        super.new(name,parent); ap=new("ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual a121_spi_if)::get(this,"","vif",vif))
            `uvm_fatal("NOVIF","Interface nao configurada")
    endfunction
    // Publica objetos novos: o assinante nunca recebe um objeto alterado depois.
    function void publish(a121_event_t kind);
        a121_observation obs=a121_observation::type_id::create("obs");
        obs.kind=kind; obs.word_id=current_word.word_id;
        obs.tx=current_word.tx; obs.last=current_word.last;
        obs.mosi=current_word.mosi; obs.miso=current_word.miso;
        obs.rx=current_word.rx; obs.ss_n=vif.a121_ss_n;
        obs.rises=current_word.rises; obs.falls=current_word.falls;
        obs.stalls=current_word.stalls;
        ap.write(obs);
    endfunction
    task run_phase(uvm_phase phase);
        forever begin
            @(posedge vif.clk);
            // Handshakes antes de NBA: os mesmos valores amostrados pelo DUT.
            if (!vif.rst_n || !vif.enable_req) begin
                if (pending) publish(CANCELLED);
                pending=0; response_seen=0;
            end else begin
                if (vif.tx_valid && vif.tx_ready) begin
                    if (pending) `uvm_error("MON_BUSY","Comando aceito com palavra pendente")
                    current_word=a121_observation::type_id::create("current_word");
                    current_word.word_id=++next_id;
                    current_word.tx=vif.tx_data; current_word.last=vif.tx_last;
                    current_word.mosi=0; current_word.miso=0;
                    pending=1; response_seen=0; publish(ACCEPTED);
                end
                if (vif.rx_valid) begin
                    if (!pending) `uvm_error("MON_RX","Resposta sem comando aceito")
                    else begin
                        if (!response_seen) begin
                            current_word.rx=vif.rx_data; publish(COMPLETED); response_seen=1;
                        end
                        if (vif.rx_ready) begin publish(CONSUMED); pending=0; end
                        else current_word.stalls++;
                    end
                end
            end
            // Pinos registrados sao observados apos NBA, ainda na mesma borda.
            #1ps;
            if (vif.rst_n && vif.enable_req) begin
                if (prev_sck != vif.a121_sck) begin
                    if (!pending || response_seen)
                        `uvm_error("MON_CLOCK","Borda SPI fora de uma palavra em curso")
                    else if (vif.a121_ss_n)
                        `uvm_error("MON_SELECT","Clock SPI com SS inativo")
                    else if (vif.a121_sck) begin
                        if (current_word.rises>=16) `uvm_error("MON_BITS","Mais de 16 bits")
                        current_word.mosi={current_word.mosi[14:0],vif.a121_mosi};
                        current_word.miso={current_word.miso[14:0],vif.a121_miso};
                        `uvm_info("BIT",$sformatf("t=%0t word=%0d bit[%0d] MOSI=%b MISO=%b",
                            $time,current_word.word_id,15-current_word.rises,
                            vif.a121_mosi,vif.a121_miso),UVM_HIGH)
                        current_word.rises++;
                    end else current_word.falls++;
                end
                if (prev_ss && !vif.a121_ss_n && !pending)
                    `uvm_error("MON_SS_START","SS ativado sem comando aceito")
                if (!prev_ss && vif.a121_ss_n) begin
                    if (!pending) `uvm_error("MON_SS","SS liberado sem palavra final")
                    else if (!current_word.last || current_word.falls!=16)
                        `uvm_error("MON_SS","SS liberado antes do fim ou com tx_last=0")
                end
            end
            prev_sck=vif.a121_sck; prev_ss=vif.a121_ss_n;
        end
    endtask
endclass

    // ---- a121_scoreboard.svh ----
class a121_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(a121_scoreboard)
    uvm_analysis_imp #(a121_observation,a121_scoreboard) analysis_export;
    a121_observation expected_word;
    bit pending=0, completed=0;
    int unsigned accepted=0, responses=0, consumed=0, cancelled=0;

    covergroup word_cg with function sample(logic [15:0] tx, logic [15:0] rx,
                                             bit last, int unsigned stalls);
        option.per_instance=1;
        cp_tx: coverpoint tx {
            bins patterns[]={16'h0000,16'hffff,16'haaaa,16'h5555,16'h8001,16'h1234};
            bins other=default;
        }
        cp_rx: coverpoint rx {
            bins patterns[]={16'h0000,16'hffff,16'haaaa,16'h5555,16'h8001,16'h1234};
            bins other=default;
        }
        cp_last: coverpoint last;
        cp_stall: coverpoint stalls { bins immediate={0}; bins held={[1:4]}; bins long_hold={[5:$]}; }
        last_x_stall: cross cp_last,cp_stall;
    endgroup

    function new(string name, uvm_component parent);
        super.new(name,parent); analysis_export=new("analysis_export",this); word_cg=new();
    endfunction
    function void write(a121_observation tr);
        case (tr.kind)
            ACCEPTED: begin
                if (pending) `uvm_error("SB_BUSY","Mais de uma palavra pendente")
                expected_word=tr; pending=1; completed=0; accepted++;
            end
            COMPLETED: begin
                if (!pending || completed) `uvm_error("SB_RX","Resposta inesperada ou duplicada")
                else begin
                    if (tr.mosi !== expected_word.tx)
                        `uvm_error("SB_MOSI",$sformatf("word=%0d esperado=%04h observado=%04h",
                                                     tr.word_id,expected_word.tx,tr.mosi))
                    if (tr.rx !== tr.miso)
                        `uvm_error("SB_MISO",$sformatf("word=%0d MISO=%04h rx_data=%04h",
                                                     tr.word_id,tr.miso,tr.rx))
                    if ($isunknown({tr.mosi,tr.miso,tr.rx})) `uvm_error("SB_X","X/Z nos dados")
                    if (tr.rises!=16 || tr.falls!=16) `uvm_error("SB_EDGES","Esperadas 16 subidas e 16 descidas")
                    if (tr.ss_n !== expected_word.last) `uvm_error("SB_LAST","SS diverge de tx_last aceito")
                end
                completed=1; responses++;
                `uvm_info("RX",$sformatf("word=%0d MOSI=%04h MISO=%04h rx_data=%04h",
                                         tr.word_id,tr.mosi,tr.miso,tr.rx),UVM_MEDIUM)
            end
            CONSUMED: begin
                if (!pending || !completed) `uvm_error("SB_CONSUME","Consumo sem resposta")
                word_cg.sample(tr.tx,tr.miso,tr.last,tr.stalls);
                pending=0; consumed++;
            end
            CANCELLED: begin
                if (!pending) `uvm_error("SB_CANCEL","Cancelamento sem palavra pendente")
                pending=0; cancelled++;
                `uvm_info("ABORT",$sformatf("word=%0d cancelada apos %0d bits",tr.word_id,tr.rises),UVM_MEDIUM)
            end
        endcase
    endfunction
    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (pending || accepted!=consumed+cancelled) `uvm_error("SB_DRAIN","Palavra perdida ou ainda pendente")
        if (consumed==0) `uvm_error("SB_EMPTY","Nenhuma transferencia verificada")
    endfunction
    function void report_phase(uvm_phase phase);
        `uvm_info("SCOREBOARD",$sformatf("aceitas=%0d respostas=%0d consumidas=%0d canceladas=%0d cobertura_dados=%.1f%%",
            accepted,responses,consumed,cancelled,word_cg.get_inst_coverage()),UVM_LOW)
    endfunction
endclass

    // ---- a121_env.svh ----
class a121_agent extends uvm_agent;
    `uvm_component_utils(a121_agent)
    uvm_sequencer #(a121_item) sequencer;
    a121_driver driver;
    a121_monitor monitor;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        monitor=a121_monitor::type_id::create("monitor",this);
        if (get_is_active()==UVM_ACTIVE) begin
            sequencer=uvm_sequencer#(a121_item)::type_id::create("sequencer",this);
            driver=a121_driver::type_id::create("driver",this);
        end
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if (get_is_active()==UVM_ACTIVE) driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
endclass

class a121_env extends uvm_env;
    `uvm_component_utils(a121_env)
    a121_agent agent;
    a121_scoreboard scoreboard;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agent=a121_agent::type_id::create("agent",this);
        scoreboard=a121_scoreboard::type_id::create("scoreboard",this);
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        agent.monitor.ap.connect(scoreboard.analysis_export);
    endfunction
endclass

    // ---- a121_test.svh ----
class a121_regression_seq extends uvm_sequence #(a121_item);
    `uvm_object_utils(a121_regression_seq)
    function new(string name="a121_regression_seq"); super.new(name); endfunction
    task control(a121_op_t op, bit level=0);
        a121_item tr=a121_item::type_id::create("control");
        start_item(tr); tr.op=op; tr.irq_value=level; finish_item(tr);
    endtask
    task word(bit [15:0] tx, bit [15:0] rx, bit last=1,
              int unsigned stalls=0, bit early=0, bit queued=0);
        a121_item tr=a121_item::type_id::create("word");
        start_item(tr);
        tr.op=WORD; tr.tx=tx; tr.slave_rx=rx; tr.last=last;
        tr.stall_cycles=stalls; tr.early_ready=early; tr.offer_next=queued;
        finish_item(tr);
    endtask
    task body();
        bit [15:0] patterns[6]='{16'h0000,16'hffff,16'haaaa,16'h5555,16'h8001,16'h1234};
        a121_abort_t stages[4]='{AT_STARTUP,MID_WORD,AT_RESPONSE,HELD_SS};
        a121_item tr;
        `uvm_info("VP01","Reset sincrono e repouso desabilitado",UVM_LOW)
        control(RESET);
        `uvm_info("VP02","TX oferecido durante partida; IRQ alto durante partida",UVM_LOW)
        control(POWER_ON); word(16'h1234,16'ha55a);
        `uvm_info("VP03_VP04_VP05","Modo 0, full-duplex, padroes e campos alterados apos aceite",UVM_LOW)
        foreach (patterns[i]) word(patterns[i],patterns[(i+1)%6]);
        `uvm_info("VP05","Proxima palavra mantida valida enquanto ocupado",UVM_LOW)
        word(16'h1234,16'ha55a,1,5,0,1);
        `uvm_info("VP06","Consumidor antecipado e resposta retida por 5 ciclos",UVM_LOW)
        word(16'h8001,16'h1234,1,0,1);
        word(16'h1234,16'h8001,1,5);
        `uvm_info("VP07","ID sintetico, tres palavras, um unico SS",UVM_LOW)
        word(16'h3000,0,0,5); word(0,0,0,2); word(0,16'h1210,1,5);
        `uvm_info("VP08","IRQ em ambas as polaridades, sem comando SPI",UVM_LOW)
        control(IRQ,0); control(IRQ,1); control(IRQ,0);
        `uvm_info("RANDOM","24 palavras randomizadas, ultimo last=1",UVM_LOW)
        repeat (24) begin
            tr=a121_item::type_id::create("random_word");
            start_item(tr);
            if (!tr.randomize()) `uvm_fatal("RAND","Falha na randomizacao")
            finish_item(tr);
        end
        word(16'haaaa,16'h5555,1);
        `uvm_info("VP09","Reset e ENABLE em partida, palavra, resposta e SS mantido",UVM_LOW)
        for (int r=0;r<2;r++) foreach (stages[i]) begin
            tr=a121_item::type_id::create("abort_case");
            start_item(tr);
            tr.op=ABORT_CASE; tr.abort_at=stages[i]; tr.use_reset=(r==1);
            tr.tx=16'h1234; tr.slave_rx=16'h5aa5;
            tr.last=(stages[i]!=HELD_SS); tr.early_ready=0;
            `uvm_info("VP09_CASE",$sformatf("reset=%b ponto=%s",tr.use_reset,tr.abort_at.name()),UVM_LOW)
            finish_item(tr);
            word(16'hc3a5,16'h8137); // recuperacao em cada um dos oito casos
        end
        control(IRQ,1); control(IRQ,0);
    endtask
endclass

class a121_uvm_test extends uvm_test;
    `uvm_component_utils(a121_uvm_test)
    a121_env env;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase); env=a121_env::type_id::create("env",this);
    endfunction
    task run_phase(uvm_phase phase);
        a121_regression_seq seq=a121_regression_seq::type_id::create("seq");
        phase.raise_objection(this);
        seq.start(env.agent.sequencer);
        #100ns; // deixa o monitor conferir o repouso apos o ultimo item
        phase.drop_objection(this);
    endtask
    function void report_phase(uvm_phase phase);
        uvm_report_server server=uvm_report_server::get_server();
        if (server.get_severity_count(UVM_ERROR)!=0 || server.get_severity_count(UVM_FATAL)!=0)
            `uvm_fatal("A121_UVM_FAIL","Erros no scoreboard, monitor ou assertions")
        else `uvm_info("A121_UVM_PASS","Sequencia terminou sem erros; consultar cobertura e lacunas do plano",UVM_NONE)
    endfunction
endclass

endpackage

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
