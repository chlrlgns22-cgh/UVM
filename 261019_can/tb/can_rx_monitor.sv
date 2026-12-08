class can_rx_monitor extends uvm_monitor;
    `uvm_component_utils(can_rx_monitor)
    virtual can_rx_if rx_if;
    uvm_analysis_port #(can_seq_item) ap;
    function new(string name,uvm_component parent);
        super.new(name,parent); ap=new("ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual can_rx_if)::get(this,"","rx_if",rx_if))
            `uvm_fatal("MON","rx_if missing")
    endfunction
    task run_phase(uvm_phase phase);
        can_seq_item tr;
        bit previous_done=0;
        forever begin
            @(rx_if.mon_cb);
            if(rx_if.mon_cb.resetn === 1'b1 &&
               rx_if.mon_cb.sw_reset === 1'b0 && (rx_if.mon_cb.rx_frame_done === 1'b1 && !previous_done)) begin
                tr=can_seq_item::type_id::create("tr");
                tr.tx_id=rx_if.mon_cb.rx_id; tr.tx_dlc=rx_if.mon_cb.rx_dlc;
                tr.tx_data=rx_if.mon_cb.rx_data; tr.tx_rtr=rx_if.mon_cb.rx_rtr;
                tr.tx_ide=rx_if.mon_cb.rx_ide;
                `uvm_info(get_type_name(),tr.convert2string(),UVM_HIGH)
                ap.write(tr);
            end
            previous_done = (rx_if.mon_cb.rx_frame_done === 1'b1);
        end
    endtask
endclass
