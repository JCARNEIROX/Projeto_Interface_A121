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
