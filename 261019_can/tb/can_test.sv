class can_base_test extends uvm_test;
    `uvm_component_utils(can_base_test)
    can_env env;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase); env=can_env::type_id::create("env",this);
    endfunction
    task drain_and_check();
        // Allow late/duplicate receive events to arrive before ending the test.
        #50000;
        if(env.scb.rx_count != env.scb.request_count)
            `uvm_error("TEST","Receive count differs from requested count")
    endtask
endclass

class can_test extends can_base_test;
    `uvm_component_utils(can_test)
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    task run_phase(uvm_phase phase);
        can_smoke_seq seq;
        phase.raise_objection(this);
        seq=can_smoke_seq::type_id::create("seq");
        seq.start(env.tx_agt.sqr);
        drain_and_check();
        phase.drop_objection(this);
    endtask
endclass

class can_full_cov_test extends can_base_test;
    `uvm_component_utils(can_full_cov_test)
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    task run_phase(uvm_phase phase);
        can_directed_seq d_seq;
        can_random_seq r_seq;
        int n=100;
        phase.raise_objection(this);
        env.cov.require_full=1;
        d_seq=can_directed_seq::type_id::create("d_seq");
        d_seq.start(env.tx_agt.sqr);
        r_seq=can_random_seq::type_id::create("r_seq");
        if($value$plusargs("NUM_RANDOM=%d",n)) begin end
        if(n<0) `uvm_fatal("TEST","NUM_RANDOM must be nonnegative")
        r_seq.num=n;
        r_seq.start(env.tx_agt.sqr);
        drain_and_check();
        phase.drop_objection(this);
    endtask
endclass
