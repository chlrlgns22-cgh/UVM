// Assertions bound to each physical controller; failures terminate the run.
module can_protocol_checks (
    input wire clk, resetn, software_reset,
    input wire tx_valid, tx_ready,
    input wire [10:0] tx_id,
    input wire [3:0] tx_dlc,
    input wire [63:0] tx_data,
    input wire tx_rtr, tx_ide, tx,
    input wire pending,
    input wire rx_done,
    input wire [3:0] rx_dlc,
    input wire [63:0] rx_data,
    input wire rx_rtr, rx_ide
);
    wire [63:0] payload_mask = (rx_rtr || rx_dlc==0) ? 64'b0 :
                              (64'hffffffffffffffff << ((8-int'(rx_dlc))*8));
    default clocking cb @(posedge clk); endclocking
    default disable iff (resetn !== 1'b1 || software_reset !== 1'b0);
    a_known_output: assert property (!$isunknown({tx,tx_ready,rx_done}))
        else $fatal(1,"Unknown CAN output after reset");
    a_ready_not_pending: assert property (tx_ready |-> !pending)
        else $fatal(1,"Ready advertised with a pending request");
    a_accept_busy: assert property ((tx_valid && tx_ready) |=> !tx_ready)
        else $fatal(1,"Accepted request did not make TX busy");
    a_hold_request: assert property ((tx_valid && !tx_ready) |=>
        $stable({tx_id,tx_dlc,tx_data,tx_rtr,tx_ide}))
        else $fatal(1,"Input frame changed while waiting for acceptance");
    a_standard_rx: assert property (rx_done |-> (rx_dlc<=8 && !rx_ide))
        else $fatal(1,"Unsupported completed RX format");
    a_payload_alignment: assert property (rx_done |-> ((rx_data & ~payload_mask)==0))
        else $fatal(1,"RX unused payload bytes are not zero");
endmodule

bind can_controller can_protocol_checks protocol_checks (
    .clk(clk),.resetn(resetn),.software_reset(axi_lite_sw_reset_can_controller),
    .tx_valid(axi_lite_tx_valid_can_tx),.tx_ready(can_tx_tx_ready_axi_lite),
    .tx_id(axi_lite_tx_id_can_tx),.tx_dlc(axi_lite_tx_dlc_can_tx),
    .tx_data(axi_lite_tx_data_can_tx),.tx_rtr(axi_lite_tx_rtr_can_tx),
    .tx_ide(axi_lite_tx_ide_can_tx),.tx(tx),.pending(u_can_tx.pending_reg),
    .rx_done(can_rx_frame_done_axi_lite),.rx_dlc(can_rx_rx_dlc_axi_lite),
    .rx_data(can_rx_rx_data_axi_lite),.rx_rtr(can_rx_rx_rtr_axi_lite),
    .rx_ide(can_rx_rx_ide_axi_lite)
);
