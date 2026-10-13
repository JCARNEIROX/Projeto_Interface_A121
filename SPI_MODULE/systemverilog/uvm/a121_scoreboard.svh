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
