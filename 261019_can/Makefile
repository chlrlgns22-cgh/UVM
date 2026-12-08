# Prefer the existing lab installation; command-line/environment overrides still work.
VCS_HOME ?= /tools/synopsys/vcs/W-2024.09-SP2
export VCS_HOME
VCS ?= $(if $(wildcard $(VCS_HOME)/bin/vcs),$(VCS_HOME)/bin/vcs,vcs)
# Reuse the machine's license configuration without storing server addresses here.
export SNPSLMD_LICENSE_FILE ?= $(shell awk '/^setenv SNPSLMD_LICENSE_FILE / {print $$3; exit}' /tools/synopsys/env/env_tools.csh 2>/dev/null)
TEST ?= can_full_cov_test
SEED ?= 1
NUM_RANDOM ?= 100
INFO_LEVEL ?= UVM_LOW
BUILD ?= build
RUN_TAG ?= $(TEST)_$(SEED)
SIM_ARGS ?=
RTL = rtl/tq_gen.v rtl/sync.v rtl/bit_timing.v rtl/can_bit_timing.v \
      rtl/rx_distuffer.v rtl/rx_crc15.v rtl/rx_frame.v rtl/can_rx.v \
      rtl/can_tx.v rtl/can_controller.v
TB = tb/can_tx_if.sv tb/can_rx_if.sv tb/can_control_if.sv tb/can_protocol_checks.sv tb/can_pkg.sv tb/tb_top.sv
CM = line+cond+fsm+tgl+branch+assert
.PHONY: all comp simv run smoke fault unit regression report report-all report-unit clean
all: simv
comp:
	mkdir -p $(BUILD)
	$(VCS) -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
	-debug_access+all -cm $(CM) +incdir+tb $(RTL) $(TB) \
	-top tb_top -Mdir=$(BUILD)/csrc -o $(BUILD)/simv -l $(BUILD)/compile.log
simv: comp
	$(MAKE) run
run:
	python3 scripts/run_checked.py $(BUILD)/simv +UVM_TESTNAME=$(TEST) \
	+ntb_random_seed=$(SEED) +UVM_VERBOSITY=$(INFO_LEVEL) +NUM_RANDOM=$(NUM_RANDOM) \
	-cm $(CM) -cm_dir $(BUILD)/coverage_$(RUN_TAG).vdb \
	-l $(BUILD)/$(RUN_TAG).log $(SIM_ARGS)
smoke:
	$(MAKE) simv TEST=can_test
fault:
	$(MAKE) simv TEST=can_fault_test
unit:
	mkdir -p $(BUILD)
	$(VCS) -full64 -sverilog -timescale=1ns/1ps -cm $(CM) \
	$(RTL) tb/can_unit_top.sv -top can_unit_top -Mdir=$(BUILD)/unit_csrc \
	-o $(BUILD)/unit_simv -l $(BUILD)/unit_compile.log
	python3 scripts/run_checked.py $(BUILD)/unit_simv -cm $(CM) \
	-cm_dir $(BUILD)/coverage_unit.vdb -l $(BUILD)/unit.log
regression: comp
	$(MAKE) run TEST=can_full_cov_test
	$(MAKE) run TEST=can_fault_test
	$(MAKE) run TEST=can_fault_test RUN_TAG=can_fault_swap_$(SEED) SIM_ARGS=+SWAP_NODES
	$(MAKE) unit
	$(MAKE) report-unit
	$(MAKE) report-all
report-all:
	$(VCS_HOME)/bin/urg -dir $(BUILD)/simv.vdb \
	$(BUILD)/coverage_can_full_cov_test_$(SEED).vdb \
	$(BUILD)/coverage_can_fault_test_$(SEED).vdb \
	$(BUILD)/coverage_can_fault_swap_$(SEED).vdb \
	-report $(BUILD)/report_all -format both
	python3 scripts/coverage_audit.py $(BUILD)/report_all
report-unit:
	$(VCS_HOME)/bin/urg -dir $(BUILD)/unit_simv.vdb $(BUILD)/coverage_unit.vdb \
	-report $(BUILD)/report_unit -format both
report:
	$(VCS_HOME)/bin/urg -dir $(BUILD)/simv.vdb $(BUILD)/coverage_$(RUN_TAG).vdb \
	-report $(BUILD)/report_$(TEST)_$(SEED) -format both
clean:
	rm -rf $(BUILD)
