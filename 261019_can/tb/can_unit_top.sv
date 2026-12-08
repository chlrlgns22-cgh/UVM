`timescale 1ns/1ps
// Module-port fault tests complement the controller integration regressions.
// No internal register/state force, deposit, or scan preload is used.
module can_unit_top;
    bit clk=0;
    always #5 clk=~clk;
    logic resetn=0, sw_reset=0;
    logic [3:0] phase=0;
    wire bit_tick=(phase==15), sample_tick=(phase==11);
    always @(posedge clk) if(!resetn) phase<=0; else phase<=phase+1'b1;
    logic valid=0, rx_error=0, rx_passive=0, bus_dominant=0, sample_invert=0;
    wire tx, ready, bus_off, error_state;
    wire [8:0] tec;
    wire [4:0] last_error;
    wire sampled = sample_invert ? !tx : (bus_dominant ? 1'b0 : ((u_tx.current_state==8) ? 1'b0 : tx));
    can_tx #(.RETRY_BACKOFF_BITS(4)) u_tx (
        .clk(clk),.resetn(resetn),.software_reset(sw_reset),.tx(tx),
        .tq_gen_bit_tick_can_tx(bit_tick),.tq_gen_sample_tick_can_tx(sample_tick),
        .tq_gen_sample_data_can_tx(sampled),
        .axi_lite_tx_id_can_tx(11'b0),.axi_lite_tx_valid_can_tx(valid),
        .axi_lite_tx_rtr_can_tx(1'b0),.axi_lite_tx_ide_can_tx(1'b0),
        .axi_lite_tx_dlc_can_tx(4'd8),.axi_lite_tx_data_can_tx(64'b0),
        .can_tx_bus_off_flag_axi_lite(bus_off),.can_tx_tx_error_state_flag_axi_lite(error_state),
        .can_tx_tx_ready_axi_lite(ready),.can_tx_tec_axi_lite(tec),
        .can_tx_last_error_state_axi_lite(last_error),
        .can_tx_sticky_peak_tec_axi_lite(),.can_tx_sticky_error_state_axi_lite(),
        .can_tx_sticky_bus_off_axi_lite(),.can_rx_ack_out_can_tx(1'b1),
        .can_rx_rx_error_flag_can_tx(rx_error),.can_rx_rx_rec_passive_can_tx(rx_passive)
    );
    logic timing_resetn=0, edge_in=0, idle_in=0;
    wire bt, st, sd, hs;
    bit_timing u_timing (
        .clk(clk),.resetn(timing_resetn),.software_reset(1'b0),.tq_tick(1'b1),
        .sync2ff(1'b1),.rx_idle(idle_in),.tx(1'b1),
        .tseg1(8'd4),.tseg2(8'd8),.sjw(8'd1),.falling_edge(edge_in),
        .bit_tick(bt),.sample_tick(st),.sample_data(sd),.hard_sync(hs)
    );
    logic frame_resetn=0, data_valid=0, stuff_error=0;
    wire frame_done, ack_out;
    wire [10:0] rx_id;
    wire [3:0] rx_dlc;
    wire [63:0] rx_data;
    wire rx_rtr, rx_ide, rx_error_out, rec_passive, rx_idle;
    logic frame_edge=0;
    rx_frame u_frame (
        .clk(clk),.resetn(frame_resetn),.software_reset(1'b0),.bus_off(1'b0),
        .falling_edge(frame_edge),.data_valid(data_valid),.data_in(1'b1),
        .stuff_error(stuff_error),.crc_error(1'b0),
        .crc_calc_en(),.crc_rx_en(),.crc_check_en(),.destuff_en(),
        .rx_error_flag(rx_error_out),.rx_rec_passive(rec_passive),.ack_out(ack_out),
        .rx_idle(rx_idle),.frame_done(frame_done),.rx_id(rx_id),.rx_dlc(rx_dlc),
        .rx_data(rx_data),.rx_rtr(rx_rtr),.rx_ide(rx_ide)
    );
    int checks=0;
    task tick(int n=1); repeat(n) @(negedge clk); endtask
    task verify(bit ok,string why);
        checks++;
        if(!ok) $fatal(1,"UNIT_CHECK: %s",why);
    endtask
    task state_wait(int target);
        for(int n=0;n<10000;n++) begin
            if(u_tx.current_state==target) return;
            tick();
        end
        $fatal(1,"unit TX state %0d timeout",target);
    endtask
    task tx_rx_error_test(int field);
        resetn=0; valid=0; rx_error=0; tick(3); resetn=1;
        for(int n=0;n<10000 && !ready;n++) tick();
        verify(ready,"TX integration completes");
        valid=1; tick(); valid=0; state_wait(field);
        // Independent RX module error notification, while TX's sampled bit matches.
        rx_error=1; state_wait(12); rx_error=0;
        verify(tec==8 && last_error==field,"RX error input aborts TX and records field/TEC");
        tick(); verify(error_state,"TX reports error state");
    endtask
    task tx_sample_error_test(int field);
        resetn=0; valid=0; rx_error=0; sample_invert=0; tick(3); resetn=1;
        for(int n=0;n<10000 && !ready;n++) tick();
        verify(ready,"TX ready before sample fault");
        valid=1; tick(); valid=0; state_wait(field);
        sample_invert=1; state_wait(12); sample_invert=0;
        verify(tec==8 && last_error==field,"sample mismatch aborts TX independently of RX error flag");
    endtask
    task timing_checks();
        timing_resetn=0; tick(3); timing_resetn=1;
        for(int n=0;n<100;n++) begin
            if(u_timing.c_state==1 && u_timing.tq_cnt_reg==2) break;
            tick();
        end
        edge_in=1; tick(); edge_in=0;
        verify(u_timing.tseg1_sjw_reg==1,"late edge correction clamps to SJW");
        // Wait for a fresh bit (resync_done clears), then an early edge in TSEG2.
        for(int n=0;n<100;n++) begin
            tick(); if(bt) break;
        end
        for(int n=0;n<100;n++) begin
            tick(); if(u_timing.c_state==2 && u_timing.tq_cnt_reg==1) break;
        end
        edge_in=1; tick(); edge_in=0;
        verify(u_timing.tseg2_sjw_reg==1,"early edge correction clamps to SJW");
        idle_in=1; edge_in=1; tick(); edge_in=0;
        verify(u_timing.c_state==0 && u_timing.tq_cnt_reg==0,"hard sync overrides current phase");
    endtask
    task frame_port_checks();
        frame_resetn=0; tick(3); frame_resetn=1;
        // Unit upstream data_valid pulses represent sampled bits at the RX parser port.
        for(int k=0;k<260;k++) begin
            for(int n=0;n<100;n++) begin
                data_valid=1; tick(); data_valid=0; tick();
                if(u_frame.c_state==1) break;
            end
            verify(u_frame.c_state==1,"RX parser returns to idle");
            frame_edge=1; tick(); frame_edge=0;
            verify(u_frame.c_state==2,"falling edge enters SOF");
            stuff_error=1; tick(); stuff_error=0;
            verify(u_frame.c_state==15 && !frame_done,"upstream stuff error aborts SOF");
        end
        verify(u_frame.rec_reg==255 && rec_passive,"SOF error path saturates REC");
    endtask
    initial begin
        int fields[7]='{2,3,4,5,6,7,15};
        tick(2);
        foreach(fields[i]) tx_rx_error_test(fields[i]);
        tx_sample_error_test(7); tx_sample_error_test(15);
        timing_checks(); frame_port_checks();
        $display("UNIT_SUMMARY checks=%0d FAIL=0",checks);
        $finish;
    end
    initial begin #10000000; $fatal(1,"Unit-test timeout"); end
endmodule
