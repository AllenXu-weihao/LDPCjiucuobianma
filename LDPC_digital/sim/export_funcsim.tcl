# Export the routed netlist so SAIF instance names match report_power.
open_checkpoint {C:/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/vivado_xc7a35t/ldpc_a35t.runs/impl_1/ldpc_board_top_routed.dcp}
write_verilog -mode funcsim -force {C:/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/sim/ldpc_board_top_funcsim.v}
puts "WROTE_FUNCSIM"
exit
