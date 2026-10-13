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
