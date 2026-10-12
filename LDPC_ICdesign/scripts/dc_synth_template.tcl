# Synopsys Design Compiler template.  Requires a licensed tool and real .db.
# Environment:
#   STD_CELL_LIB_DB  absolute path to the target .db
#   LDPC_CLK_NS      optional clock period, default 10.0

if {![info exists ::env(STD_CELL_LIB_DB)]} {
    error "Set STD_CELL_LIB_DB to the target standard-cell .db"
}
set CLK_NS 10.0
if {[info exists ::env(LDPC_CLK_NS)]} { set CLK_NS $::env(LDPC_CLK_NS) }

set_app_var search_path [list ../rtl [file dirname $::env(STD_CELL_LIB_DB)]]
set_app_var target_library [list $::env(STD_CELL_LIB_DB)]
set_app_var link_library "* $::env(STD_CELL_LIB_DB)"

# Analyze separately.  The frozen v4 ldpc_params.vh has a compilation-unit
# include guard around module-local parameters; one list-style analyze call
# can suppress the second include in some Verilog frontends.
analyze -format verilog ../rtl/ldpc_syndrome.v
analyze -format verilog ../rtl/ldpc_minsum.v
analyze -format verilog ../rtl/ldpc_mvm.v
analyze -format verilog ../rtl/ldpc_decoder.v
analyze -format verilog ../rtl/ldpc_fpga_top.v
analyze -format verilog ../rtl/ldpc_asic_top.v
elaborate ldpc_asic_top -parameters "W=6,DEPLOYED=1"
current_design ldpc_asic_top
link
check_design

create_clock -name core_clk -period $CLK_NS [get_ports clk]
set_clock_uncertainty [expr {$CLK_NS * 0.10}] [get_clocks core_clk]
set_input_delay [expr {$CLK_NS * 0.20}] -clock core_clk \
    [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_output_delay [expr {$CLK_NS * 0.20}] -clock core_clk [all_outputs]
set_false_path -from [get_ports rst_n]

compile_ultra

file mkdir reports
report_qor              > reports/qor.rpt
report_area -hierarchy  > reports/area.rpt
report_timing -max_paths 20 -delay_type max > reports/timing_max.rpt
report_timing -max_paths 20 -delay_type min > reports/timing_min.rpt
report_power -hierarchy > reports/power_pre_activity.rpt
write -format verilog -hierarchy -output reports/ldpc_asic_top_mapped.v
write_sdc reports/ldpc_asic_top_mapped.sdc

