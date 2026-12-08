`uvm_analysis_imp_decl(_req)
`uvm_analysis_imp_decl(_tx)
`uvm_analysis_imp_decl(_rx)
class can_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(can_scoreboard)
    uvm_analysis_imp_req #(can_seq_item,can_scoreboard) req_imp;
    uvm_analysis_imp_tx #(can_seq_item,can_scoreboard) tx_imp;
    uvm_analysis_imp_rx #(can_seq_item,can_scoreboard) rx_imp;
    uvm_analysis_port #(can_seq_item) checked_ap;
    can_seq_item req_q[$], tx_q[$], rx_q[$];
    int unsigned request_count=0, tx_count=0, rx_count=0;
    int unsigned pass_count=0, fail_count=0;
    function new(string name,uvm_component parent);
        super.new(name,parent);
        req_imp=new("req_imp",this); tx_imp=new("tx_imp",this);
        rx_imp=new("rx_imp",this); checked_ap=new("checked_ap",this);
    endfunction
    function void write_req(can_seq_item tr);
        can_seq_item copy; $cast(copy,tr.clone());
        req_q.push_back(copy); request_count++; compare_pending();
    endfunction
    function void write_tx(can_seq_item tr);
        can_seq_item copy; $cast(copy,tr.clone());
        tx_q.push_back(copy); tx_count++; compare_pending();
    endfunction
    function void write_rx(can_seq_item tr);
        can_seq_item copy; $cast(copy,tr.clone());
        rx_q.push_back(copy); rx_count++; compare_pending();
    endfunction
    function void compare_pending();
        can_seq_item requested, sent, received;
        logic [63:0] mask;
        bit ok;
        while(req_q.size() && tx_q.size() && rx_q.size()) begin
            requested=req_q.pop_front(); sent=tx_q.pop_front(); received=rx_q.pop_front();
            // Request -> driver is checked across every input bit, including unused bytes.
            ok=(requested.tx_id === sent.tx_id && requested.tx_dlc === sent.tx_dlc &&
                requested.tx_rtr === sent.tx_rtr && requested.tx_ide === sent.tx_ide &&
                requested.tx_data === sent.tx_data);
            if(!ok) `uvm_error("DRIVER_MISMATCH",$sformatf("REQ %s / TX %s",
                                   requested.convert2string(),sent.convert2string()))
            mask=sent.payload_mask();
            if(received.tx_id !== sent.tx_id || received.tx_dlc !== sent.tx_dlc ||
               received.tx_rtr !== sent.tx_rtr || received.tx_ide !== sent.tx_ide ||
               (received.tx_data & mask) !== (sent.tx_data & mask)) begin
                ok=0;
                `uvm_error("RX_MISMATCH",$sformatf("TX %s / RX %s MASK=%016h",
                           sent.convert2string(),received.convert2string(),mask))
            end
            if(ok) begin
                pass_count++; checked_ap.write(received);
                `uvm_info("SCB_PASS",received.convert2string(),UVM_HIGH)
            end else fail_count++;
        end
    endfunction
    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if(request_count==0 || request_count!=tx_count || tx_count!=rx_count ||
           req_q.size() || tx_q.size() || rx_q.size() || fail_count!=0)
            `uvm_error("SCB_INCOMPLETE",$sformatf("REQ=%0d TX=%0d RX=%0d pending=%0d/%0d/%0d FAIL=%0d",
                request_count,tx_count,rx_count,req_q.size(),tx_q.size(),rx_q.size(),fail_count))
    endfunction
    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("SCB_SUMMARY",$sformatf("REQ=%0d TX=%0d RX=%0d PASS=%0d FAIL=%0d",
            request_count,tx_count,rx_count,pass_count,fail_count),UVM_LOW)
    endfunction
endclass
