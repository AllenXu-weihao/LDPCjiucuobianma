# ============================================================================
#  v4 SAIF 回注 · 步骤 3/3 —— 把 SAIF 反标进实现后设计，出「真实活动率」功耗报告
# ----------------------------------------------------------------------------
#  用法（cwd = LDPC_digital）：
#    & "E:\Vivado_2018.3\Vivado\2018.3\bin\vivado.bat" -mode batch -source sim_v4\saif\report_power_saif_v4.tcl
#    可选第 1 个参数选档位：ce4（默认）/ ce2 / ce1 / clk36
#    ★ 必须与步骤 1 用同一档位（SAIF 是在该档网表上录的）
#
#  与 v3 的差别：
#    v3 是「手工打开实现设计后在 Tcl console 里粘两行」；
#    这里用 open_checkpoint 全自动，一条命令出报告。
#
#  产物：sim_v4/saif/ldpc_board_top_v4_power_saif_<档位>.rpt
# ============================================================================

set script_dir  [file normalize [file dirname [info script]]]
set digital_dir [file normalize [file join $script_dir .. ..]]

array set PROJ {
    ce4   vivado_xc7a35t_v4_ce4
    ce2   vivado_xc7a35t_v4_ce2
    ce1   vivado_xc7a35t_v4_ce1
    clk36 vivado_xc7a35t_v4_clk36.0
}
array set RUN {
    ce4   ldpc_a35t_v4_ce4
    ce2   ldpc_a35t_v4_ce2
    ce1   ldpc_a35t_v4_ce1
    clk36 ldpc_a35t_v4_clk36.0
}

set TIER [expr {$argc > 0 ? [lindex $argv 0] : "ce4"}]
if {![info exists PROJ($TIER)]} {
    error "档位必须是 ce4 / ce2 / ce1 / clk36，收到: $TIER"
}

set dcp  [file join $digital_dir $PROJ($TIER) $RUN($TIER).runs impl_1 ldpc_board_top_routed.dcp]
set saif [file join $script_dir ldpc_decode_v4.saif]
set rpt  [file join $script_dir ldpc_board_top_v4_power_saif_$TIER.rpt]

if {![file exists $dcp]}  { error "找不到实现后检查点: $dcp" }
if {![file exists $saif]} { error "找不到 SAIF: $saif —— 请先跑 run_saif_v4_all.bat" }

puts "==== SAIF 步骤 3/3：反标 + 出功耗报告（档位 = $TIER）===="
open_checkpoint $dcp
read_saif -strip_path {tb_saif_board_v4/dut} $saif
report_power -file $rpt
close_design

puts "POWER-RPT=$rpt"
puts "SAIF-POWER-DONE"
