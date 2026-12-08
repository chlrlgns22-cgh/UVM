class can_tx_agent extends uvm_agent;
    `uvm_component_utils(can_tx_agent)
    uvm_sequencer #(can_seq_item) sqr;
    can_driver drv;
    can_tx_monitor mon;
    function new(string name,uvm_component parent);
        super.new(name,parent); is_active=UVM_ACTIVE;
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        sqr=uvm_sequencer#(can_seq_item)::type_id::create("sqr",this);
        drv=can_driver::type_id::create("drv",this);
        mon=can_tx_monitor::type_id::create("mon",this);
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
endclass
