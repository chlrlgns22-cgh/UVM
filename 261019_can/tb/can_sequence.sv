class can_base_seq extends uvm_sequence #(can_seq_item);
    `uvm_object_utils(can_base_seq)
    function new(string name="can_base_seq"); super.new(name); endfunction
    task send_frame(logic [10:0] id, int dlc, bit rtr, logic [63:0] data);
        can_seq_item item = can_seq_item::type_id::create("item");
        start_item(item);
        item.tx_id=id; item.tx_dlc=dlc; item.tx_rtr=rtr;
        item.tx_ide=0; item.tx_data=data;
        finish_item(item);
    endtask
endclass

class can_directed_seq extends can_base_seq;
    `uvm_object_utils(can_directed_seq)
    function new(string name="can_directed_seq"); super.new(name); endfunction
    task body();
        logic [10:0] ids[4] = '{11'h000,11'h001,11'h400,11'h7ff};
        logic [63:0] patterns[5] = '{64'h0,64'hffffffffffffffff,
                                    64'h5555555555555555,64'haaaaaaaaaaaaaaaa,64'h0123456789abcdef};
        foreach(ids[i]) begin
            for(int dlc=0; dlc<=8; dlc++) begin
                foreach(patterns[p]) send_frame(ids[i],dlc,0,patterns[p]);
                send_frame(ids[i],dlc,1,64'h0123456789abcdef);
            end
        end
    endtask
endclass

class can_random_seq extends can_base_seq;
    `uvm_object_utils(can_random_seq)
    int unsigned num=100;
    function new(string name="can_random_seq"); super.new(name); endfunction
    task body();
        repeat(num) begin
            can_seq_item item=can_seq_item::type_id::create("item");
            start_item(item);
            if(!item.randomize()) `uvm_fatal("SEQ","randomize failed")
            finish_item(item);
        end
    endtask
endclass

class can_smoke_seq extends can_base_seq;
    `uvm_object_utils(can_smoke_seq)
    function new(string name="can_smoke_seq"); super.new(name); endfunction
    task body(); send_frame(11'h123,8,0,64'h0123456789abcdef); endtask
endclass
