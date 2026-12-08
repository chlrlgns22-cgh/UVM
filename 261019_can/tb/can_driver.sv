class can_driver extends uvm_driver #(can_seq_item);
    `uvm_component_utils(can_driver)
    virtual can_tx_if tx_if;
    uvm_analysis_port #(can_seq_item) req_ap;
    localparam int WAIT_CYCLES=100000;
    function new(string name,uvm_component parent);
        super.new(name,parent); req_ap=new("req_ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual can_tx_if)::get(this,"","tx_if",tx_if))
            `uvm_fatal("DRV","tx_if missing")
    endfunction
    task wait_ready();
        for(int i=0;i<WAIT_CYCLES;i++) begin
            @(tx_if.drv_cb);
            if(tx_if.drv_cb.tx_ready === 1'b1) return;
        end
        `uvm_fatal("DRV_TIMEOUT","TX ready timeout (ACK/error/bus integration)")
    endtask
    task run_phase(uvm_phase phase);
        tx_if.drv_cb.resetn <= 0;
        tx_if.drv_cb.sw_reset <= 0;
        tx_if.drv_cb.tx_valid <= 0;
        tx_if.drv_cb.tx_id <= 0; tx_if.drv_cb.tx_dlc <= 0;
        tx_if.drv_cb.tx_data <= 0; tx_if.drv_cb.tx_rtr <= 0;
        tx_if.drv_cb.tx_ide <= 0;
        repeat(8) @(tx_if.drv_cb);
        tx_if.drv_cb.resetn <= 1;
        forever begin
            seq_item_port.get_next_item(req);
            drive_transfer(req);
            seq_item_port.item_done();
        end
    endtask
    task drive_transfer(can_seq_item item);
        can_seq_item snapshot;
        wait_ready();
        if(item.tx_ide !== 0 || item.tx_dlc > 8)
            `uvm_fatal("DRV","Only standard CAN frames DLC 0..8 supported")
        $cast(snapshot,item.clone());
        req_ap.write(snapshot);
        tx_if.drv_cb.tx_id <= item.tx_id;
        tx_if.drv_cb.tx_dlc <= item.tx_dlc;
        tx_if.drv_cb.tx_data <= item.tx_data;
        tx_if.drv_cb.tx_rtr <= item.tx_rtr;
        tx_if.drv_cb.tx_ide <= item.tx_ide;
        tx_if.drv_cb.tx_valid <= 1;
        // DUT accepts valid && ready on the next rising edge.
        @(tx_if.drv_cb);
        if(tx_if.drv_cb.tx_ready !== 1'b1)
            `uvm_fatal("DRV","ready disappeared before acceptance")
        tx_if.drv_cb.tx_valid <= 0;
        // Observe busy before waiting for completion; do not mistake old ready for done.
        @(tx_if.drv_cb);
        if(tx_if.drv_cb.tx_ready !== 1'b0)
            `uvm_fatal("DRV","DUT did not accept frame")
        wait_ready();
    endtask
endclass
