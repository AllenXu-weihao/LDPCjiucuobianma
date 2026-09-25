# Reach the cycle where start is high, then record only the decode window.
run -all
open_saif {C:/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/sim/ldpc_decode.saif}
set nets [get_objects -r /tb_saif_board/dut/*]
puts "SAIF_OBJECT_COUNT=[llength $nets]"
log_saif $nets
run -all
close_saif
puts "SAIF_CLOSED"
quit
