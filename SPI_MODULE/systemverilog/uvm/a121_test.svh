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
