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
