# xsim batch for the version 2 post-implementation functional sim.
# First run -all hits $stop at start. Record only the decode window.
run -all
open_saif {C:/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/sim/ldpc_decode_v2.saif}
set nets [get_objects -r /tb_saif_board_v2/dut/*]
puts "SAIF_OBJECT_COUNT=[llength $nets]"
log_saif $nets
run -all
close_saif
puts "SAIF_CLOSED"
quit
