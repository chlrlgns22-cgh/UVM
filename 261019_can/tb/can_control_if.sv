// Testbench controls only. Faults are injected at module input pins, never FSM registers.
interface can_control_if(input logic clk);
    logic a_enable=1, b_enable=1;
    logic external_tx=1;
    logic a_override_en=0, a_override_value=1;
    logic [10:0] peer_id=0;
    logic [3:0] peer_dlc=0;
    logic [63:0] peer_data=0;
    logic peer_valid=0, peer_rtr=0;
    logic [7:0] brp=9, tseg1=13, tseg2=2, sjw=1;
    wire ready_b, bus_off_a, bus_off_b;
    wire [8:0] tec_a, tec_b;
    wire [4:0] last_error_a;
    wire [11:0] retry_backoff_a;
    wire [3:0] bit_count_a;
    wire [4:0] state_a, state_b, rx_state_b;
    wire [7:0] rec_b;
    wire passive_a, passive_b, rx_error_b;
    wire sample_a, bit_a, tx_a, tx_b, bus_value;
    wire rx_done_a;
    wire [10:0] rx_id_a;
    wire [3:0] rx_dlc_a;
    wire [63:0] rx_data_a;
    wire rx_rtr_a, rx_ide_a;
    int unsigned count_a=0, count_b=0;
endinterface
