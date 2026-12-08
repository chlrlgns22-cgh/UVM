// Directed robustness tests. Internal signals are observed only; all stimulus
// enters through reset, configuration, request, or CAN RX pins.
class can_fault_test extends uvm_test;
    `uvm_component_utils(can_fault_test)
    virtual can_tx_if tx_if;
    virtual can_rx_if rx_if;
    virtual can_control_if ctrl;
    int checks=0, failures=0, scenario=0, last_failures=0;
    can_coverage reverse_cov;
    int brp_bin, seg1_bin, seg2_bin;
    int reset_domain_v, reset_state_v;
    int rx_field_v; bit rx_saturated_v;
    bit last_stuff_hit;
    int stuff_candidate[11];
    covergroup robustness_cg;
        option.per_instance=1;
        cp_scenario: coverpoint scenario { bins scenarios[]={[0:29]}; }
    endgroup
    covergroup rx_error_cg;
        option.per_instance=1;
        cp_field: coverpoint rx_field_v { bins phases[]={[3:10]}; }
        cp_saturated: coverpoint rx_saturated_v { bins active={0}; bins saturated={1}; }
        cx_field_counter: cross cp_field,cp_saturated;
    endgroup
    covergroup reset_cg;
        option.per_instance=1;
        cp_domain: coverpoint reset_domain_v { bins tx={0}; bins rx={1}; }
        cp_state: coverpoint reset_state_v { bins states[]={[1:17]}; }
        cx_reset: cross cp_domain,cp_state;
    endgroup
    covergroup timing_cg;
        option.per_instance=1;
        cp_brp: coverpoint brp_bin { bins values[]={9,31,32,255}; }
        cp_seg1: coverpoint seg1_bin { bins values[]={1,6,13,16}; }
        cp_seg2: coverpoint seg2_bin { bins values[]={1,2,8}; }
        cx_timing: cross cp_brp,cp_seg1,cp_seg2;
    endgroup
    function new(string name,uvm_component parent);
        super.new(name,parent); robustness_cg=new(); timing_cg=new(); rx_error_cg=new(); reset_cg=new();
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        reverse_cov=can_coverage::type_id::create("reverse_cov",this);
        reverse_cov.require_full=1;
        if(!uvm_config_db#(virtual can_tx_if)::get(this,"","tx_if",tx_if) ||
           !uvm_config_db#(virtual can_rx_if)::get(this,"","rx_if",rx_if) ||
           !uvm_config_db#(virtual can_control_if)::get(this,"","ctrl",ctrl))
            `uvm_fatal("FAULT","Missing interfaces")
    endfunction
    function void verify(bit condition,string message);
        checks++;
        if(!condition) begin failures++; `uvm_error("FAULT_CHECK",message) end
    endfunction
    task cycles(int n); repeat(n) @(negedge ctrl.clk); endtask
    task reset_nodes();
        @(negedge ctrl.clk);
        ctrl.external_tx=1; ctrl.a_override_en=0;
        ctrl.a_enable=1; ctrl.b_enable=1;
        ctrl.peer_valid=0; ctrl.peer_rtr=0;
        tx_if.resetn=0; tx_if.sw_reset=0; tx_if.tx_valid=0;
        tx_if.tx_id=0; tx_if.tx_dlc=0; tx_if.tx_data=0;
        tx_if.tx_rtr=0; tx_if.tx_ide=0;
        cycles(8); tx_if.resetn=1;
        wait_ready();
    endtask
    task wait_ready(int limit=2000000);
        for(int i=0;i<limit;i++) begin
            cycles(1);
            if(tx_if.tx_ready===1'b1 && ctrl.ready_b===1'b1) return;
        end
        `uvm_fatal("FAULT_TIMEOUT",$sformatf("ready timeout A=%0d B=%0d TEC=%0d REC=%0d",
            ctrl.state_a,ctrl.state_b,ctrl.tec_a,ctrl.rec_b))
    endtask
    task wait_a_done(int limit=2000000);
        // Skip the acceptance edge before observing ready.
        cycles(2);
        for(int i=0;i<limit;i++) begin
            if(tx_if.tx_ready===1'b1) return;
            cycles(1);
        end
        `uvm_fatal("FAULT_TIMEOUT",$sformatf("A completion timeout state=%0d TEC=%0d",ctrl.state_a,ctrl.tec_a))
    endtask
    task request_a(logic [10:0] id=11'h123, int dlc=8,
                   logic [63:0] data=64'h0123456789abcdef);
        @(negedge ctrl.clk);
        tx_if.tx_id=id; tx_if.tx_dlc=dlc; tx_if.tx_data=data;
        tx_if.tx_valid=1;
        cycles(1); tx_if.tx_valid=0;
    endtask
    task wait_state(int state_value,int limit=10000000);
        for(int i=0;i<limit;i++) begin
            if(ctrl.state_a==state_value) return;
            cycles(1);
        end
        `uvm_fatal("FAULT_TIMEOUT",$sformatf("state %0d not reached, actual %0d TEC=%0d",
                    state_value,ctrl.state_a,ctrl.tec_a))
    endtask
    function void mark(int value);
        scenario=value;
        if(failures==last_failures) robustness_cg.sample();
        last_failures=failures;
        `uvm_info("FAULT_SCENARIO",$sformatf("scenario %0d completed",value),UVM_LOW)
    endfunction
    task software_reset_test();
        reset_nodes(); request_a(); wait_state(5);
        tx_if.sw_reset=1; cycles(4);
        verify(ctrl.tec_a==0 && ctrl.rec_b==0,"software reset clears error counters");
        tx_if.sw_reset=0; wait_ready();
        request_a(); wait_a_done(); cycles(20);
        verify(ctrl.count_b==1,"software reset aborts old request and new frame succeeds");
        mark(0);
    endtask
    task arbitration_test();
        reset_nodes();
        @(negedge ctrl.clk);
        tx_if.tx_id=11'h700; tx_if.tx_dlc=1; tx_if.tx_data=64'ha500000000000000;
        ctrl.peer_id=11'h100; ctrl.peer_dlc=1; ctrl.peer_data=64'h5a00000000000000;
        tx_if.tx_valid=1; ctrl.peer_valid=1;
        cycles(1); tx_if.tx_valid=0; ctrl.peer_valid=0;
        wait_state(14);
        verify(ctrl.tec_a==0,"arbitration loss does not increase TEC");
        wait_a_done(); wait_ready(); cycles(20);
        verify(ctrl.count_b==2 && rx_if.rx_id==11'h700,"loser retries after winner");
        verify(ctrl.tec_a==0 && ctrl.tec_b==0,"arbitration completes without TX errors");
        mark(1);
    endtask
    task ack_retry_test();
        reset_nodes(); ctrl.b_enable=0;
        request_a(); wait_state(17);
        verify(ctrl.tec_a>=24 && !ctrl.bus_off_a,"ACK loss increments TEC and enters retry backoff");
        ctrl.b_enable=1;
        wait_a_done(); cycles(20);
        verify(ctrl.count_b==1,"request survives backoff and is received after ACK returns");
        verify(ctrl.tec_a>=23,"successful retry decrements TEC by one");
        mark(2);
    endtask
    task bus_off_test();
        bit saw_passive=0;
        reset_nodes(); ctrl.b_enable=0; request_a();
        for(int i=0;i<10000000;i++) begin
            cycles(1);
            if(ctrl.tec_a>=128 && ctrl.passive_a) saw_passive=1;
            if(ctrl.bus_off_a) break;
            if(i==9999999) `uvm_fatal("FAULT_TIMEOUT","bus-off not reached")
        end
        verify(saw_passive,"error-passive observed before bus-off");
        verify(ctrl.tec_a>=256,"bus-off threshold reached");
        wait_state(16);
        verify(ctrl.tx_a==1,"bus-off node releases bus");
        ctrl.external_tx=0; cycles(500);
        verify(ctrl.state_a==16 && ctrl.bit_count_a<2,"dominant bus restarts bus-off idle recovery count");
        ctrl.external_tx=1;
        wait_a_done();
        verify(ctrl.tec_a==0 && !ctrl.bus_off_a,"128 idle sequences recover bus-off");
        ctrl.b_enable=1; wait_ready(); request_a(); wait_a_done(); cycles(20);
        verify(ctrl.count_b==1,"fresh transmission works after bus-off recovery");
        mark(3);
    endtask
    task tx_field_error(int phase_value,int scenario_value);
        reset_nodes(); request_a(0,8,0);
        wait_state(phase_value);
        // Allow the field's output to settle; inject before its sample point.
        cycles(3);
        ctrl.a_override_value=~ctrl.tx_a; ctrl.a_override_en=1;
        for(int i=0;i<1000;i++) begin
            cycles(1);
            if(ctrl.bit_a) break;
            if(i==999) `uvm_fatal("FAULT_TIMEOUT","bit boundary not observed")
        end
        cycles(1); ctrl.a_override_en=0;
        for(int i=0;i<2000 && ctrl.tec_a==0;i++) cycles(1);
        verify(ctrl.tec_a>0,$sformatf("phase %0d injected bit error increments TEC",phase_value));
        verify(ctrl.last_error_a==phase_value,$sformatf("phase %0d first error diagnostic actual=%0d",phase_value,ctrl.last_error_a));
        wait_a_done(); cycles(20);
        verify(ctrl.count_b>=1,$sformatf("phase %0d retries successfully",phase_value));
        mark(scenario_value);
    endtask
    // Independent CAN serial source: CRC and bit stuffing are generated here,
    // not by can_tx. 'fault' selects an intentional malformed frame.
    task raw_frame(int fault=0,int drift=0,
                   bit [10:0] id=11'h2a5,bit [7:0] data=8'h96);
        bit raw[$], stuffed[$], is_stuff[$];
        bit last, fb;
        int run;
        bit [14:0] crc=0;
        last_stuff_hit=0;
        raw.push_back(0);
        for(int i=10;i>=0;i--) raw.push_back(id[i]);
        raw.push_back(0); raw.push_back(0); raw.push_back(0);
        for(int i=3;i>=0;i--) raw.push_back(i==0);
        for(int i=7;i>=0;i--) raw.push_back(data[i]);
        foreach(raw[i]) begin
            fb=raw[i]^crc[14]; crc={crc[13:0],1'b0};
            if(fb) crc^=15'h4599;
        end
        if(fault==1) crc^=15'h0001;
        for(int i=14;i>=0;i--) raw.push_back(crc[i]);
        run=0; last=1;
        foreach(raw[i]) begin
            if(raw[i]==last) run++; else begin last=raw[i]; run=1; end
            stuffed.push_back(raw[i]); is_stuff.push_back(0);
            if(run==5) begin
                stuffed.push_back(fault==2 ? last : !last); is_stuff.push_back(1);
                last=!last; run=1;
            end
        end
        // Ensure a stuff bit exists for the stuffing-error scenario.
        if(fault==2) begin
            // Rebuild a five-dominant run beginning at SOF.
            stuffed.delete(); repeat(6) stuffed.push_back(0);
            repeat(48) stuffed.push_back(1);
        end
        stuffed.push_back(fault==3 ? 0 : 1); // CRC delimiter
        stuffed.push_back(1);                // ACK slot (receiver drives dominant)
        stuffed.push_back(fault==4 ? 0 : 1); // ACK delimiter
        for(int i=0;i<7;i++) stuffed.push_back((fault==5 && i==2) ? 0 : 1);
        repeat(3) stuffed.push_back(1);
        foreach(stuffed[i]) begin
            ctrl.external_tx=stuffed[i];
            if(fault>=100 && !last_stuff_hit && i<is_stuff.size() &&
               is_stuff[i] && ctrl.rx_state_b==(fault-100)) begin
                ctrl.external_tx=!stuffed[i]; last_stuff_hit=1;
            end
            if(fault==30 && (i%4)==0) cycles(185);
            else if(fault==30 && (i%4)==1) cycles(135);
            else cycles(160+drift);
        end
        ctrl.external_tx=1; cycles(4000);
    endtask
    task rx_faults();
        for(int f=0;f<=5;f++) begin
            reset_nodes(); ctrl.a_enable=0;
            raw_frame(f);
            if(f==0) begin
                verify(ctrl.count_b==1 && rx_if.rx_id==11'h2a5 &&
                      rx_if.rx_dlc==1 && rx_if.rx_data==64'h9600000000000000,
                      "independent serial BFM valid CRC/stuffing/data accepted");
            end else begin
                verify(ctrl.count_b==0,$sformatf("malformed RX frame %0d rejected",f));
                verify(ctrl.rec_b>0,$sformatf("RX fault %0d increments REC",f));
            end
            mark(11+f);
        end
    endtask
    task rec_passive_test();
        reset_nodes(); ctrl.a_enable=0;
        repeat(260) raw_frame(1);
        verify(ctrl.rec_b==255 && ctrl.passive_b,"REC saturates at 255 and enters passive");
        // Exercise every targeted error path again with REC already saturated.
        for(int state_value=3;state_value<=10;state_value++) begin
            raw_frame(100+state_value,0,stuff_candidate[state_value],stuff_candidate[state_value]^8'h5a);
            verify(last_stuff_hit && ctrl.rec_b==255,"stuff fault retains saturated REC");
            if(last_stuff_hit && ctrl.rec_b==255) begin
                rx_field_v=state_value; rx_saturated_v=1; rx_error_cg.sample();
            end
        end
        raw_frame(3); raw_frame(4); raw_frame(5);
        verify(ctrl.rec_b==255,"form faults retain saturated REC");
        raw_frame(0);
        verify(ctrl.rec_b==127,"successful RX from passive clamps REC to 127");
        verify(ctrl.count_b==1,"valid RX after repeated CRC faults succeeds");
        mark(17);
    endtask
    task timing_test();
        int brps[4]='{9,31,32,255};
        int seg1s[4]='{1,6,13,16};
        int seg2s[3]='{1,2,8};
        foreach(brps[i]) foreach(seg1s[j]) foreach(seg2s[k]) begin
            ctrl.brp=brps[i]; ctrl.tseg1=seg1s[j]; ctrl.tseg2=seg2s[k];
            reset_nodes(); measure_timing(); request_a(); wait_a_done(); cycles(20);
            verify(ctrl.count_b==1 && rx_if.rx_data==64'h0123456789abcdef,
                  $sformatf("timing BRP=%0d TSEG1=%0d TSEG2=%0d",brps[i],seg1s[j],seg2s[k]));
            brp_bin=brps[i]; seg1_bin=seg1s[j]; seg2_bin=seg2s[k];
            if(ctrl.count_b==1 && ctrl.tec_a==0) timing_cg.sample();
        end
        ctrl.brp=9; ctrl.tseg1=13; ctrl.tseg2=2;
        mark(18);
    endtask
    task reset_busy_test();
        reset_nodes(); request_a(); wait_state(5);
        reset_nodes();
        verify(ctrl.tec_a==0 && ctrl.count_b==0,"hardware reset aborts frame");
        request_a(); wait_a_done(); cycles(20);
        verify(ctrl.count_b==1,"hardware reset recovery"); mark(19);
    endtask
    task idle_busy_test();
        reset_nodes(); ctrl.external_tx=0; cycles(500);
        tx_if.tx_id=11'h123; tx_if.tx_dlc=8; tx_if.tx_data=64'h0123456789abcdef;
        tx_if.tx_valid=1; cycles(100);
        verify(tx_if.tx_ready==0,"busy bus stalls input request");
        ctrl.external_tx=1; wait_ready(); cycles(1); tx_if.tx_valid=0;
        wait_a_done(); cycles(20);
        verify(ctrl.count_b==1,"pending request starts after bus idle"); mark(20);
    endtask
    task measure_timing();
        int n=0, sample_at=0;
        while(!ctrl.bit_a) cycles(1);
        do begin
            cycles(1); n++;
            if(ctrl.sample_a) sample_at=n;
        end while(!ctrl.bit_a && n<100000);
        verify(n==(int'(ctrl.brp)+1)*(1+int'(ctrl.tseg1)+int'(ctrl.tseg2)),
               $sformatf("bit period expected=%0d actual=%0d",(int'(ctrl.brp)+1)*(1+int'(ctrl.tseg1)+int'(ctrl.tseg2)),n));
        verify(sample_at==(int'(ctrl.brp)+1)*(1+int'(ctrl.tseg1)),
               $sformatf("sample point expected=%0d actual=%0d",(int'(ctrl.brp)+1)*(1+int'(ctrl.tseg1)),sample_at));
    endtask
    task reverse_sweep();
        logic [10:0] ids[4]='{0,1,11'h400,11'h7ff};
        logic [63:0] patterns[5]='{0,64'hffffffffffffffff,64'h5555555555555555,
                                  64'haaaaaaaaaaaaaaaa,64'h0123456789abcdef};
        can_seq_item observed;
        logic [63:0] mask;
        int previous_count;
        reset_nodes();
        foreach(ids[i]) for(int dlc=0;dlc<=8;dlc++) for(int pat=0;pat<6;pat++) begin
            wait_ready(); previous_count=ctrl.count_a;
            ctrl.peer_id=ids[i]; ctrl.peer_dlc=dlc;
            ctrl.peer_data=patterns[pat%5]; ctrl.peer_rtr=(pat==5);
            ctrl.peer_valid=1; cycles(1); ctrl.peer_valid=0; cycles(2);
            for(int n=0;n<100000;n++) begin
                if(ctrl.ready_b) break;
                cycles(1);
                if(n==99999) `uvm_fatal("FAULT_TIMEOUT","reverse frame timeout")
            end
            wait_ready(); cycles(20);
            observed=can_seq_item::type_id::create("reverse_frame");
            observed.tx_id=ctrl.rx_id_a; observed.tx_dlc=ctrl.rx_dlc_a;
            observed.tx_rtr=ctrl.rx_rtr_a; observed.tx_ide=ctrl.rx_ide_a;
            observed.tx_data=ctrl.rx_data_a; mask=observed.payload_mask();
            verify(ctrl.count_a==previous_count+1 && observed.tx_id===ids[i] &&
                   observed.tx_dlc===dlc[3:0] && observed.tx_rtr===(pat==5) &&
                   observed.tx_ide===0 &&
                   (observed.tx_data & mask)===(ctrl.peer_data & mask) && ctrl.tec_b==0,
                   $sformatf("reverse %s",observed.convert2string()));
            if(failures==last_failures) reverse_cov.write(observed);
        end
        mark(23);
    endtask
    task resync_test();
        for(int sjw=1;sjw<=4;sjw++) begin
            ctrl.tseg1=11; ctrl.tseg2=4;
            for(int drift=-1;drift<=1;drift+=2) begin
                ctrl.sjw=sjw; reset_nodes(); ctrl.a_enable=0;
                raw_frame(0,drift);
                verify(ctrl.count_b==1 && ctrl.rec_b==0 && rx_if.rx_data==64'h9600000000000000,
                       $sformatf("SJW=%0d serial source clock drift=%0d/160",sjw,drift));
            end
        end
        ctrl.sjw=1; ctrl.tseg1=11; ctrl.tseg2=4;
        reset_nodes(); ctrl.a_enable=0; raw_frame(30);
        verify(ctrl.count_b==1 && ctrl.rec_b==0,"phase jitter with SJW-clamped correction");
        ctrl.tseg1=13; ctrl.tseg2=2; mark(24);
    endtask
    task stuff_fault_sweep();
        bit found;
        for(int state_value=3;state_value<=10;state_value++) begin
            found=0;
            for(int candidate=0;candidate<256;candidate++) begin
                reset_nodes(); ctrl.a_enable=0;
                raw_frame(100+state_value,0,candidate,candidate^8'h5a);
                if(last_stuff_hit) begin
                    stuff_candidate[state_value]=candidate;
                    verify(ctrl.count_b==0 && ctrl.rec_b>0,
                           $sformatf("stuff error in RX phase %0d rejects frame",state_value));
                    if(ctrl.count_b==0 && ctrl.rec_b>0) begin
                        rx_field_v=state_value; rx_saturated_v=0; rx_error_cg.sample();
                    end
                    found=1; break;
                end
            end
            verify(found,$sformatf("found a serial stuff bit in RX phase %0d",state_value));
        end
        mark(25);
    endtask
    task recovery_disturbance_test();
        int old_tec;
        reset_nodes(); ctrl.b_enable=0; request_a(); wait_state(12);
        old_tec=ctrl.tec_a;
        ctrl.a_override_value=1; ctrl.a_override_en=1; cycles(320);
        ctrl.a_override_en=0;
        verify(ctrl.tec_a>old_tec,"dominant error flag bit mismatch increases TEC");
        wait_state(13); ctrl.external_tx=0; cycles(1000);
        verify(ctrl.state_a==13 && ctrl.bit_count_a<2,"dominant delimiter restarts recessive count");
        ctrl.external_tx=1; wait_state(17); cycles(1000);
        ctrl.external_tx=0; cycles(400);
        verify(ctrl.state_a==17 && ctrl.retry_backoff_a<2,"bus activity restarts retry backoff");
        ctrl.external_tx=1; ctrl.b_enable=1; wait_a_done();
        reset_nodes(); request_a(); wait_state(11);
        ctrl.external_tx=0; cycles(800);
        verify(ctrl.state_a==11 && ctrl.bit_count_a<2,"dominant IFS delays next frame");
        ctrl.external_tx=1; wait_ready(); mark(26);
    endtask
    task integration_test();
        reset_nodes(); tx_if.sw_reset=1; cycles(4);
        ctrl.external_tx=0; tx_if.sw_reset=0; cycles(2000);
        verify(ctrl.state_a==0 && !tx_if.tx_ready,"dominant bus prevents integration");
        ctrl.external_tx=1; wait_ready(); request_a(); wait_a_done(); cycles(20);
        verify(ctrl.count_b==1,"integration recovers after recessive idle"); mark(27);
        reset_nodes(); ctrl.a_enable=0;
        ctrl.external_tx=0; cycles(4); ctrl.external_tx=1; cycles(800);
        verify(ctrl.count_b==0 && ctrl.rec_b==0 && ctrl.rx_state_b==1,
               "short SOF glitch rejected without accepting a frame"); mark(28);
    endtask
    task wait_rx_state(int state_value);
        for(int n=0;n<100000;n++) begin
            if(ctrl.rx_state_b==state_value) return;
            cycles(1);
        end
        `uvm_fatal("FAULT_TIMEOUT",$sformatf("RX state %0d timeout actual=%0d",state_value,ctrl.rx_state_b))
    endtask
    task reset_sweep();
        for(int state_value=1;state_value<=17;state_value++) begin
            reset_nodes();
            if(state_value==14) begin
                ctrl.external_tx=0; wait_state(14);
            end else if(state_value!=1) begin
                if(state_value inside {12,13,16,17}) ctrl.b_enable=0;
                request_a(0,8,0); wait_state(state_value);
            end
            tx_if.resetn=0; cycles(3);
            verify(ctrl.state_a==0 && ctrl.tec_a==0,
                   $sformatf("hardware reset from TX state %0d",state_value));
            reset_domain_v=0; reset_state_v=state_value; reset_cg.sample();
            // reset_nodes restores reset, peer, bus, and configuration controls.
        end
        for(int state_value=1;state_value<=17;state_value++) begin
            reset_nodes();
            if(state_value>=15) begin
                ctrl.a_enable=0; ctrl.external_tx=0;
                wait_rx_state(15);
                if(state_value!=15) begin
                    ctrl.external_tx=1; wait_rx_state(state_value);
                end
            end else if(state_value!=1) begin
                request_a(0,8,0); wait_rx_state(state_value);
            end
            tx_if.sw_reset=1; cycles(3);
            verify(ctrl.rx_state_b==0 && ctrl.rec_b==0,
                   $sformatf("software reset from RX state %0d",state_value));
            reset_domain_v=1; reset_state_v=state_value; reset_cg.sample();
        end
        reset_nodes();
        // Simultaneous hardware/software reset is also a legal input combination.
        tx_if.resetn=0; tx_if.sw_reset=1; cycles(3);
        verify(ctrl.tec_a==0 && ctrl.rec_b==0,"simultaneous resets clear error counters");
        reset_nodes(); mark(29);
    endtask
    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        software_reset_test(); arbitration_test(); ack_retry_test(); bus_off_test();
        tx_field_error(2,4); tx_field_error(3,5); tx_field_error(4,6);
        tx_field_error(5,7); tx_field_error(6,8); tx_field_error(7,9);
        tx_field_error(15,10);
        tx_field_error(9,21); tx_field_error(10,22);
        rx_faults(); stuff_fault_sweep(); rec_passive_test(); timing_test(); reset_busy_test(); idle_busy_test();
        reverse_sweep(); resync_test(); recovery_disturbance_test(); integration_test(); reset_sweep();
        phase.drop_objection(this);
    endtask
    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        verify(robustness_cg.get_inst_coverage()==100.0,"all robustness scenarios executed");
        verify(timing_cg.get_inst_coverage()==100.0,"all selected timing crosses executed");
        verify(rx_error_cg.get_inst_coverage()==100.0,"RX field x counter-level error cross");
        verify(reset_cg.get_inst_coverage()==100.0,"reset-domain x state cross");
    endfunction
    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("FAULT_SUMMARY",$sformatf("checks=%0d FAIL=%0d scenarios=%0.2f timing_cross=%0.2f rx_error_cross=%0.2f reset_cross=%0.2f",
                  checks,failures,robustness_cg.get_inst_coverage(),
                  timing_cg.cx_timing.get_inst_coverage(),rx_error_cg.cx_field_counter.get_inst_coverage(),reset_cg.cx_reset.get_inst_coverage()),UVM_LOW)
    endfunction
endclass
