# NanGate 45nm, 36 MHz, pre-layout power for the frozen v4 core.
# Compare against FPGA clk36 SAIF: dynamic 0.030 W, total 0.101 W.

set RTL /mnt/c/Users/123/Desktop/LDPC_ICdesign/rtl
set OUT /mnt/c/Users/123/Desktop/LDPC_ICdesign/reports/dc_nangate45_36mhz
file mkdir $OUT

set_app_var search_path [concat $RTL $::search_path]
set_app_var target_library "NangateOpenCellLibrary_typical.db"
set_app_var link_library "* $target_library"

foreach f {
  ldpc_syndrome.v
  ldpc_minsum.v
  ldpc_mvm.v
  ldpc_decoder.v
  ldpc_fpga_top.v
  ldpc_asic_top.v
} {
  if {[analyze -format verilog [file join $RTL $f]] == 0} {
    puts "ANALYZE_FAIL $f"
    quit
  }
}

elaborate ldpc_asic_top -parameters "W=6,DEPLOYED=1"
current_design ldpc_asic_top
link
uniquify
check_design > $OUT/check_design.rpt

create_clock -name core_clk -period 27.778 [get_ports clk]
set_clock_uncertainty 0.2 [get_clocks core_clk]
set_input_delay 1.0 -clock core_clk \
  [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_output_delay 1.0 -clock core_clk [all_outputs]
set_false_path -from [get_ports rst_n]

compile_ultra

report_qor > $OUT/qor.rpt
report_area -hierarchy > $OUT/area.rpt
report_timing -delay_type max -max_paths 5 -significant_digits 3 > $OUT/timing.rpt
report_power -hierarchy -significant_digits 6 > $OUT/power_default.rpt

# Pessimistic activity: every net toggles 0.5 times per clock, probability 0.5.
# Used as an upper-side check so a low ASIC number is not an idle-vector artifact.
set_switching_activity -static_probability 0.5 -toggle_rate 0.5 \
  -base_clock core_clk [get_nets -hierarchical *]
report_power -hierarchy -significant_digits 6 > $OUT/power_toggle0p5.rpt

write -format verilog -hierarchy -output $OUT/ldpc_asic_top_mapped.v
puts "DC_DONE"
quit
