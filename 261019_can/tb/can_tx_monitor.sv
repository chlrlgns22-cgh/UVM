class can_tx_monitor extends uvm_monitor;
    `uvm_component_utils(can_tx_monitor)
    virtual can_tx_if tx_if;
    uvm_analysis_port #(can_seq_item) ap;
    function new(string name,uvm_component parent);
        super.new(name,parent); ap=new("ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual can_tx_if)::get(this,"","tx_if",tx_if))
            `uvm_fatal("MON","tx_if missing")
    endfunction
    task run_phase(uvm_phase phase);
        can_seq_item tr;

        forever begin
            @(tx_if.mon_cb);
            if(tx_if.mon_cb.resetn === 1'b1 &&
               tx_if.mon_cb.sw_reset === 1'b0 && (tx_if.mon_cb.tx_valid === 1'b1 && tx_if.mon_cb.tx_ready === 1'b1)) begin
                tr=can_seq_item::type_id::create("tr");
                tr.tx_id=tx_if.mon_cb.tx_id; tr.tx_dlc=tx_if.mon_cb.tx_dlc;
                tr.tx_data=tx_if.mon_cb.tx_data; tr.tx_rtr=tx_if.mon_cb.tx_rtr;
                tr.tx_ide=tx_if.mon_cb.tx_ide;
                `uvm_info(get_type_name(),tr.convert2string(),UVM_HIGH)
                ap.write(tr);
            end

        end
    endtask
endclass
