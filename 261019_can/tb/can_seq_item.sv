class can_seq_item extends uvm_sequence_item;
    rand logic [10:0] tx_id;
    rand logic [3:0] tx_dlc;
    rand logic [63:0] tx_data;
    rand logic tx_rtr;
    rand logic tx_ide;
    constraint legal_frame { tx_dlc inside {[0:8]}; tx_ide == 0; }
    `uvm_object_utils_begin(can_seq_item)
        `uvm_field_int(tx_id, UVM_ALL_ON)
        `uvm_field_int(tx_dlc, UVM_ALL_ON)
        `uvm_field_int(tx_data, UVM_ALL_ON)
        `uvm_field_int(tx_rtr, UVM_ALL_ON)
        `uvm_field_int(tx_ide, UVM_ALL_ON)
    `uvm_object_utils_end
    function new(string name="can_seq_item"); super.new(name); endfunction
    // Byte zero occupies [63:56]; remote frames carry no payload.
    function logic [63:0] payload_mask();
        if (tx_rtr || tx_dlc == 0) return 64'b0;
        return 64'hffffffffffffffff << ((8-int'(tx_dlc))*8);
    endfunction
    function string convert2string();
        return $sformatf("ID=%03h DLC=%0d RTR=%b IDE=%b DATA=%016h",
                         tx_id, tx_dlc, tx_rtr, tx_ide, tx_data);
    endfunction
endclass
