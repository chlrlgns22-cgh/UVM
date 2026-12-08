# Coverage closure status

Raw LINE/COND/TOGGLE/FSM/BRANCH percentages remain visible in URG. No coverage exclusions are applied.
A passing finite simulation suite is not a proof that every reachable input sequence has been verified.

## Reproduction

```bash
make regression
```

This executes normal traffic, fault/recovery tests in both physical node orientations,
module-port unit tests, and generates `build/report_all` plus `build/report_unit`.
The unit report is separate because its instance hierarchy differs from `tb_top`.
Do not merge these DBs by pretending the instance hierarchies are identical.

`build/report_all/coverage_remaining.json` lists missing integration source lines and,
where applicable, a separate unit-test source-line witness. These are not exclusions.

## Structured targets

- Data-frame and RTR end-to-end comparison, including input request vs TX monitor.
- ID/DLC/RTR and payload pattern cross coverage in both directions.
- Error/recovery scenarios and RX error-field × REC active/saturated cross.
- BRP/TSEG1/TSEG2 cross and measured bit/sample timing.
- TX/RX state × reset-domain cross: hardware reset from each TX state and software reset from each RX state.
- Six bound assertions per physical node, with nonvacuous success reported by URG.
- Public module-port unit tests for independently asserted RX error notifications,
  RX SOF parser error reporting, and SJW early/late clamp branches.

## Source-level reachability observations

These observations are based on RTL control flow, not an exhaustive formal proof of the whole design.
They are deliberately not encoded as coverage exclusions.

### RX payload alignment with DLC=0

`rtl/rx_frame.v` calls `align_rx_data_msb` only in RX_DATA. RX_DLC sends DLC=0
and RTR directly to RX_CRC. The registered DLC is not changed during RX_DATA.
Thus the helper's explicit DLC=0 case cannot execute through the current module port path.
A test of a received DLC=0 frame still verifies the real no-payload behavior.

### TX_IFS: neither success nor pending

TX_IFS is entered either from successful TX_EOF, with frame_success=1, or from
TX_ERROR_DEL, while the buffered request remains pending. Reset takes the FSM
to TX_BUS_INTEGRATION instead. The final TX_IFS `else` requiring both flags to be
zero therefore has no current normal entry path. Reset/corruption of an internal
register without resetting the FSM is outside these pin-level tests.

### TX_STUFF -> TX_IDLE

cb_state initializes to TX_IDLE, but before every actual entry into TX_STUFF the
originating field assigns cb_state to ARBITRATION, CONTROL, DATA, CRC, or CRC_DEL.
Reset aborts STUFF to BUS_INTEGRATION. The statically inferred STUFF->IDLE arc
is not a normal port-reachable transition. Reset sweeps test the real STUFF reset arc.

### RX_SOF upstream stuff_error

The connected destuffer resets its same-bit count while destuff_en=0 in IDLE.
A single SOF bit cannot already contain a five-bit stuffing violation. The parser's
SOF/stuff_error guard is nevertheless tested at the rx_frame public module input,
including REC saturation. That unit test is evidence about the parser port contract,
not a claim that the integration can naturally generate this combination.

## Remaining work / scope

Raw code coverage is not 100%; condition/toggle combinations still require individual
classification, including constant or constrained configuration bits. Do not equate
100% covergroup targets with complete CAN compliance or proven full coverage closure.
No formal reachability proof or exclusion sign-off is included. Extended CAN/CAN FD,
all physical-layer behaviors, and unrestricted invalid timing settings remain outside
this standard-frame digital model.
