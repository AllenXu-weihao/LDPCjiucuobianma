# ============================================================================
#  MVM-stub 差值实验 · 步骤 2/3（xsim 内部脚本，由 xsim -tclbatch 执行）
# ----------------------------------------------------------------------------
#  节奏与真版 run_saif_v4.tcl 完全一致：
#    run -all → open_saif → log_saif → run -all → close_saif
#  只有 SAIF 落盘目录不同（本目录），避免覆盖真版 ldpc_decode_v4.saif。
# ============================================================================

set SAIF_DIR  {C:/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/sim_v4/saif/stub}
set saif_file [file join $SAIF_DIR ldpc_decode_v4_stub.saif]

run -all
open_saif $saif_file
set nets [get_objects -r /tb_saif_board_v4/dut/*]
puts "SAIF_OBJECT_COUNT=[llength $nets]"
log_saif $nets
run -all
close_saif
puts "SAIF_CLOSED"
puts "SAIF_FILE=$saif_file"
quit
