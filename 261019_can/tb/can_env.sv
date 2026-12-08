class can_env extends uvm_env;
    `uvm_component_utils(can_env)
    can_tx_agent tx_agt;
    can_rx_agent rx_agt;
    can_scoreboard scb;
    can_coverage cov;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        tx_agt=can_tx_agent::type_id::create("tx_agt",this);
        rx_agt=can_rx_agent::type_id::create("rx_agt",this);
        scb=can_scoreboard::type_id::create("scb",this);
        cov=can_coverage::type_id::create("cov",this);
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        tx_agt.drv.req_ap.connect(scb.req_imp);
        tx_agt.mon.ap.connect(scb.tx_imp);
        rx_agt.mon.ap.connect(scb.rx_imp);
        // Coverage only counts received frames that passed both comparisons.
        scb.checked_ap.connect(cov.analysis_export);
    endfunction
endclass
