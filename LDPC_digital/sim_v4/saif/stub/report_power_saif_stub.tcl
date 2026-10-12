# ============================================================================
#  MVM-stub 差值实验 · SAIF 步骤 3/3 —— 反标进 stub 工程，出「真实活动率」功耗
# ----------------------------------------------------------------------------
#  用法（cwd = LDPC_digital）：
#    vivado -mode batch -source sim_v4\saif\stub\report_power_saif_stub.tcl -tclargs ce4
#    ★ 必须与步骤 1/2 用同一 tier（SAIF 是在该档网表上录的）
#
#  产物：sim_v4/saif/stub/ldpc_board_top_v4_power_saif_stub_<tier>.rpt
# ============================================================================

set script_dir  [file normalize [file dirname [info script]]]
set digital_dir [file normalize [file join $script_dir .. .. ..]]

set TIER [expr {$argc > 0 ? [lindex $argv 0] : "ce4"}]
if {[lsearch -exact {ce4 ce2 ce1 clk36} $TIER] < 0} {
    error "tier must be ce4 / ce2 / ce1 / clk36 (got: $TIER)"
}

set proj [file join $digital_dir vivado_xc7a35t_v4_stub_$TIER]
set run  ldpc_a35t_v4_stub_$TIER
set dcp  [file join $proj $run.runs impl_1 ldpc_board_top_routed.dcp]
set saif [file join $script_dir ldpc_decode_v4_stub.saif]
set rpt  [file join $script_dir ldpc_board_top_v4_power_saif_stub_$TIER.rpt]

if {![file exists $dcp]}  { error "找不到 stub 检查点: $dcp" }
if {![file exists $saif]} { error "找不到 SAIF: $saif —— 请先跑 run_saif_stub_all.bat" }

puts "==== MVM-stub 步骤 3/3：反标 + 出功耗报告（tier = $TIER）===="
open_checkpoint $dcp
read_saif -strip_path {tb_saif_board_v4/dut} $saif
report_power -file $rpt
close_design

puts "POWER-RPT=$rpt"
puts "STUB-SAIF-POWER-DONE"
