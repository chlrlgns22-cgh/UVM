class can_coverage extends uvm_subscriber #(can_seq_item);
    `uvm_component_utils(can_coverage)
    logic [10:0] id_v;
    logic [3:0] dlc_v;
    bit rtr_v;
    int pattern_v;
    int unsigned sample_count=0;
    bit require_full=0;
    covergroup can_cg;
        option.per_instance=1;
        cp_id: coverpoint id_v {
            bins zero={0}; bins low={[1:1023]};
            bins high={[1024:2046]}; bins maximum={2047};
        }
        cp_dlc: coverpoint dlc_v { bins length[]={[0:8]}; }
        cp_rtr: coverpoint rtr_v { bins data_frame={0}; bins remote_frame={1}; }
        // Only transmitted payload bytes determine the pattern class.
        cp_pattern: coverpoint pattern_v iff(!rtr_v && dlc_v!=0) {
            bins zeros={0}; bins ones={1}; bins alternating55={2};
            bins alternatingAA={3}; bins other={4};
        }
        cx_id_dlc_rtr: cross cp_id, cp_dlc, cp_rtr;
        cx_dlc_pattern: cross cp_dlc, cp_pattern iff(!rtr_v && dlc_v!=0) {
            ignore_bins no_payload=binsof(cp_dlc) intersect {0};
        }
        cx_id_pattern: cross cp_id, cp_pattern iff(!rtr_v && dlc_v!=0);
    endgroup
    function new(string name,uvm_component parent);
        super.new(name,parent); can_cg=new();
    endfunction
    function void write(can_seq_item t);
        logic [63:0] mask, data;
        sample_count++; id_v=t.tx_id; dlc_v=t.tx_dlc; rtr_v=t.tx_rtr;
        mask=t.payload_mask(); data=t.tx_data & mask;
        if(data==0) pattern_v=0;
        else if(data==mask) pattern_v=1;
        else if(data==(64'h5555555555555555 & mask)) pattern_v=2;
        else if(data==(64'haaaaaaaaaaaaaaaa & mask)) pattern_v=3;
        else pattern_v=4;
        can_cg.sample();
    endfunction
    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if(require_full && can_cg.get_inst_coverage()<100.0)
            `uvm_error("COVERAGE_HOLE","Functional/cross coverage below 100 percent")
    endfunction
    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("COV_SUMMARY",$sformatf("samples=%0d overall=%0.2f ID=%0.2f DLC=%0.2f RTR=%0.2f pattern=%0.2f",
            sample_count,can_cg.get_inst_coverage(),can_cg.cp_id.get_inst_coverage(),
            can_cg.cp_dlc.get_inst_coverage(),can_cg.cp_rtr.get_inst_coverage(),
            can_cg.cp_pattern.get_inst_coverage()),UVM_LOW)
        `uvm_info("COV_CROSS",$sformatf("IDxDLCxRTR=%0.2f DLCxPATTERN=%0.2f IDxPATTERN=%0.2f",
            can_cg.cx_id_dlc_rtr.get_inst_coverage(),can_cg.cx_dlc_pattern.get_inst_coverage(),
            can_cg.cx_id_pattern.get_inst_coverage()),UVM_LOW)
    endfunction
endclass
