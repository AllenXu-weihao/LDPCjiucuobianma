# ============================================================================
#  v4 SAIF 回注 · 步骤 2/3（xsim 内部脚本，由 xsim -tclbatch 执行）
# ----------------------------------------------------------------------------
#  节奏（与 v3 的 run_saif.tcl 完全一致）：
#    1. run -all  —— 先跑到 TB 里的 $stop（start 电平刚拉高）
#    2. open_saif —— 从这一刻开始录音（前面 POR/消抖段不计入，窗口干净）
#    3. log_saif  —— 登记 dut 层次下所有对象
#    4. run -all  —— 跑到 $finish（解码完成）
#    5. close_saif —— 落盘
#
#  注意：路径写死为本机绝对路径（与 v3 风格一致）。目录若搬移请改这里。
# ============================================================================

set SAIF_DIR  {C:/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/sim_v4/saif}
set saif_file [file join $SAIF_DIR ldpc_decode_v4.saif]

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
