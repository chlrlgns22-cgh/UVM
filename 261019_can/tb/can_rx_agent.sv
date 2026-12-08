class can_rx_agent extends uvm_agent;
    `uvm_component_utils(can_rx_agent)

    can_rx_monitor mon;
    function new(string name,uvm_component parent);
        super.new(name,parent); is_active=UVM_PASSIVE;
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        mon=can_rx_monitor::type_id::create("mon",this);
    endfunction

endclass
