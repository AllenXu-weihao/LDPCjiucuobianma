# xsim batch: record gate activity from SAIF_ARM until the testbench finishes.
set saif_file {C:/Users/123/Desktop/LDPC_ICdesign/reports/dc_nangate45_36mhz/ldpc_asic_36mhz.saif}

run -all
open_saif $saif_file
set nets [get_objects -r /tb_saif_asic_gate/dut/*]
puts "SAIF_OBJECT_COUNT=[llength $nets]"
log_saif $nets
run -all
close_saif
puts "SAIF_CLOSED"
puts "SAIF_FILE=$saif_file"
quit
