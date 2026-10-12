# Back-annotate the 36 MHz gate-level SAIF onto the mapped netlist.
# Same library, clock and wire-load as the unannotated run.

set OUT /mnt/c/Users/123/Desktop/LDPC_ICdesign/reports/dc_nangate45_36mhz

set_app_var search_path [concat /usr/synopsys/pdk/Nangate45/db $::search_path]
set_app_var target_library "NangateOpenCellLibrary_typical.db"
set_app_var link_library "* $target_library"

read_verilog -netlist [file join $OUT ldpc_asic_top_mapped_saif.v]
current_design ldpc_asic_top_W6_DEPLOYED1
link

set_operating_conditions typical
set_wire_load_mode top
set_wire_load_model -name 5K_hvratio_1_1 [current_design]

create_clock -name core_clk -period 27.778 [get_ports clk]
set_clock_uncertainty 0.2 [get_clocks core_clk]

redirect -file [file join $OUT saif_annotate.log] {
  if {[catch {
    read_saif -input [file join $OUT ldpc_asic_36mhz.saif] \
      -instance_name {ldpc_asic_top_W6_DEPLOYED1} \
      -auto_map_names \
      -verbose
  } msg]} {
    puts "READ_SAIF_FAIL $msg"
  } else {
    puts "READ_SAIF_OK"
  }
}

set clk_tr [get_attribute [get_nets clk] toggle_rate]
set clk_sp [get_attribute [get_nets clk] static_probability]
puts "CLK_TR=$clk_tr CLK_SP=$clk_sp"

report_power -hierarchy -significant_digits 6 > [file join $OUT power_saif.rpt]
puts "DC_SAIF_DONE"
quit
