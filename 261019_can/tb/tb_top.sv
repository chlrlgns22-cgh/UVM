`timescale 1ns / 1ps
import uvm_pkg::*;
import can_pkg::*;

module tb_top;
    logic clk;
    bit swap_nodes = $test$plusargs("SWAP_NODES");
    wire [1:0] node_ready, node_bus_off, node_rx_done, node_rx_rtr, node_rx_ide;
    wire [8:0] node_tec[2];
    wire [4:0] node_last_error[2];
    wire [10:0] node_rx_id[2];
    wire [3:0] node_rx_dlc[2];
    wire [63:0] node_rx_data[2];

    initial clk = 1'b0;
    always #6.25 clk = ~clk;

    can_tx_if tx_if (.clk(clk));
    can_rx_if rx_if (.clk(clk));
    can_control_if ctrl(.clk(clk));

    assign rx_if.resetn   = tx_if.resetn;
    assign rx_if.sw_reset = tx_if.sw_reset;

    localparam [7:0] BRP = 8'd9;
    localparam [7:0] TSEG1 = 8'd13;
    localparam [7:0] TSEG2 = 8'd2;
    localparam [7:0] SJW = 8'd1;

    wire tx_a;
    wire tx_b;
    wire can_bus;

    assign can_bus = tx_a & tx_b & ctrl.external_tx;
    assign ctrl.tx_a = swap_nodes ? tx_b : tx_a;
    assign ctrl.tx_b = swap_nodes ? tx_a : tx_b;
    assign ctrl.bus_value = can_bus;
    assign ctrl.retry_backoff_a = swap_nodes ? dut2.u_can_tx.retry_backoff_reg : dut.u_can_tx.retry_backoff_reg;
    assign ctrl.bit_count_a = swap_nodes ? dut2.u_can_tx.bit_cnt : dut.u_can_tx.bit_cnt;
    assign ctrl.state_a = swap_nodes ? dut2.u_can_tx.current_state : dut.u_can_tx.current_state;
    assign ctrl.state_b = swap_nodes ? dut.u_can_tx.current_state : dut2.u_can_tx.current_state;
    assign ctrl.rx_state_b = swap_nodes ? dut.u_can_rx.u_rx_frame.c_state : dut2.u_can_rx.u_rx_frame.c_state;
    assign ctrl.rec_b = swap_nodes ? dut.u_can_rx.u_rx_frame.rec_reg : dut2.u_can_rx.u_rx_frame.rec_reg;
    assign ctrl.passive_a = swap_nodes ? dut2.u_can_tx.tx_error_flag_reg : dut.u_can_tx.tx_error_flag_reg;
    assign ctrl.passive_b = swap_nodes ? dut.u_can_tx.tx_error_flag_reg : dut2.u_can_tx.tx_error_flag_reg;
    assign ctrl.rx_error_b = swap_nodes ? dut.w_can_rx_rx_error_flag_can_tx : dut2.w_can_rx_rx_error_flag_can_tx;
    assign ctrl.sample_a = swap_nodes ? dut2.w_can_bit_timing_sample_tick_can : dut.w_can_bit_timing_sample_tick_can;
    assign ctrl.bit_a = swap_nodes ? dut2.w_can_bit_timing_bit_tick_can : dut.w_can_bit_timing_bit_tick_can;
    always @(posedge clk) begin
        if (!tx_if.resetn || tx_if.sw_reset) begin
            ctrl.count_a <= 0;
            ctrl.count_b <= 0;
        end else begin
            if (ctrl.rx_done_a) ctrl.count_a <= ctrl.count_a + 1;
            if (rx_if.rx_frame_done) ctrl.count_b <= ctrl.count_b + 1;
        end
    end


    assign tx_if.tx_ready = swap_nodes ? node_ready[1] : node_ready[0];
    assign ctrl.ready_b = swap_nodes ? node_ready[0] : node_ready[1];
    assign ctrl.bus_off_a = swap_nodes ? node_bus_off[1] : node_bus_off[0];
    assign ctrl.bus_off_b = swap_nodes ? node_bus_off[0] : node_bus_off[1];
    assign ctrl.tec_a = swap_nodes ? node_tec[1] : node_tec[0];
    assign ctrl.tec_b = swap_nodes ? node_tec[0] : node_tec[1];
    assign ctrl.last_error_a = swap_nodes ? node_last_error[1] : node_last_error[0];
    assign ctrl.rx_done_a = swap_nodes ? node_rx_done[1] : node_rx_done[0];
    assign ctrl.rx_id_a = swap_nodes ? node_rx_id[1] : node_rx_id[0];
    assign ctrl.rx_dlc_a = swap_nodes ? node_rx_dlc[1] : node_rx_dlc[0];
    assign ctrl.rx_data_a = swap_nodes ? node_rx_data[1] : node_rx_data[0];
    assign ctrl.rx_rtr_a = swap_nodes ? node_rx_rtr[1] : node_rx_rtr[0];
    assign ctrl.rx_ide_a = swap_nodes ? node_rx_ide[1] : node_rx_ide[0];
    assign rx_if.rx_frame_done = swap_nodes ? node_rx_done[0] : node_rx_done[1];
    assign rx_if.rx_id = swap_nodes ? node_rx_id[0] : node_rx_id[1];
    assign rx_if.rx_dlc = swap_nodes ? node_rx_dlc[0] : node_rx_dlc[1];
    assign rx_if.rx_data = swap_nodes ? node_rx_data[0] : node_rx_data[1];
    assign rx_if.rx_rtr = swap_nodes ? node_rx_rtr[0] : node_rx_rtr[1];
    assign rx_if.rx_ide = swap_nodes ? node_rx_ide[0] : node_rx_ide[1];

    can_controller dut (
        .clk(clk),
        .resetn(tx_if.resetn && (swap_nodes ? ctrl.b_enable : ctrl.a_enable)),
        .axi_lite_sw_reset_can_controller(tx_if.sw_reset),

        .axi_lite_brp_can_bit_timing  (ctrl.brp),
        .axi_lite_tseg1_can_bit_timing(ctrl.tseg1),
        .axi_lite_tseg2_can_bit_timing(ctrl.tseg2),
        .axi_lite_sjw_can_bit_timing  (ctrl.sjw),

        // input from cpu
        .axi_lite_tx_id_can_tx   (swap_nodes ? ctrl.peer_id : tx_if.tx_id),
        .axi_lite_tx_valid_can_tx(swap_nodes ? ctrl.peer_valid : tx_if.tx_valid),
        .axi_lite_tx_rtr_can_tx  (swap_nodes ? ctrl.peer_rtr : tx_if.tx_rtr),
        .axi_lite_tx_ide_can_tx  (swap_nodes ? 1'b0 : tx_if.tx_ide),
        .axi_lite_tx_dlc_can_tx  (swap_nodes ? ctrl.peer_dlc : tx_if.tx_dlc),
        .axi_lite_tx_data_can_tx (swap_nodes ? ctrl.peer_data : tx_if.tx_data),

        // output to cpu
        .can_tx_bus_off_flag_axi_lite       (node_bus_off[0]),
        .can_tx_tx_error_state_flag_axi_lite(),
        .can_tx_tx_ready_axi_lite           (node_ready[0]),
        .can_tx_tec_axi_lite                (node_tec[0]),
        .can_tx_last_error_state_axi_lite   (node_last_error[0]),
        .can_tx_sticky_peak_tec_axi_lite    (),
        .can_tx_sticky_error_state_axi_lite (),
        .can_tx_sticky_bus_off_axi_lite     (),

        // output to axi_lite
        .can_rx_frame_done_axi_lite(node_rx_done[0]),
        .can_rx_rx_id_axi_lite     (node_rx_id[0]),
        .can_rx_rx_dlc_axi_lite    (node_rx_dlc[0]),
        .can_rx_rx_data_axi_lite   (node_rx_data[0]),
        .can_rx_rx_rtr_axi_lite    (node_rx_rtr[0]),
        .can_rx_rx_ide_axi_lite    (node_rx_ide[0]),

        .rx((!swap_nodes && ctrl.a_override_en) ? ctrl.a_override_value : can_bus),
        .tx(tx_a)
    );

    can_controller dut2 (
        .clk(clk),
        .resetn(tx_if.resetn && (swap_nodes ? ctrl.a_enable : ctrl.b_enable)),
        .axi_lite_sw_reset_can_controller(tx_if.sw_reset),

        .axi_lite_brp_can_bit_timing  (ctrl.brp),
        .axi_lite_tseg1_can_bit_timing(ctrl.tseg1),
        .axi_lite_tseg2_can_bit_timing(ctrl.tseg2),
        .axi_lite_sjw_can_bit_timing  (ctrl.sjw),

        // input from cpu
        .axi_lite_tx_id_can_tx   (swap_nodes ? tx_if.tx_id : ctrl.peer_id),
        .axi_lite_tx_valid_can_tx(swap_nodes ? tx_if.tx_valid : ctrl.peer_valid),
        .axi_lite_tx_rtr_can_tx  (swap_nodes ? tx_if.tx_rtr : ctrl.peer_rtr),
        .axi_lite_tx_ide_can_tx  (swap_nodes ? tx_if.tx_ide : 1'b0),
        .axi_lite_tx_dlc_can_tx  (swap_nodes ? tx_if.tx_dlc : ctrl.peer_dlc),
        .axi_lite_tx_data_can_tx (swap_nodes ? tx_if.tx_data : ctrl.peer_data),

        // output to cpu
        .can_tx_bus_off_flag_axi_lite       (node_bus_off[1]),
        .can_tx_tx_error_state_flag_axi_lite(),
        .can_tx_tx_ready_axi_lite           (node_ready[1]),
        .can_tx_tec_axi_lite                (node_tec[1]),
        .can_tx_last_error_state_axi_lite   (node_last_error[1]),
        .can_tx_sticky_peak_tec_axi_lite    (),
        .can_tx_sticky_error_state_axi_lite (),
        .can_tx_sticky_bus_off_axi_lite     (),

        // output to axi_lite
        .can_rx_frame_done_axi_lite(node_rx_done[1]),
        .can_rx_rx_id_axi_lite     (node_rx_id[1]),
        .can_rx_rx_dlc_axi_lite    (node_rx_dlc[1]),
        .can_rx_rx_data_axi_lite   (node_rx_data[1]),
        .can_rx_rx_rtr_axi_lite    (node_rx_rtr[1]),
        .can_rx_rx_ide_axi_lite    (node_rx_ide[1]),

        .rx((swap_nodes && ctrl.a_override_en) ? ctrl.a_override_value : can_bus),
        .tx(tx_b)
    );

    initial begin
        // Enable optional waves with +WAVES; no waveform overhead by default.
        if ($test$plusargs("WAVES")) begin
            $dumpfile("can.vcd");
            $dumpvars(0);
        end
    end

    initial begin
        #2000000000;
        $fatal(1, "Global CAN simulation timeout");
    end

    initial begin
        uvm_config_db#(virtual can_tx_if)::set(null, "*", "tx_if", tx_if);
        uvm_config_db#(virtual can_rx_if)::set(null, "*", "rx_if", rx_if);

        uvm_config_db#(virtual can_control_if)::set(null,"*","ctrl",ctrl);
        run_test("can_test");
    end
endmodule
