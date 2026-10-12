# ============================================================================
#  v4 STUB 工程 —— 「矩阵乘能耗差值」实验专用
# ----------------------------------------------------------------------------
#  与 create_vivado_2018.3_v4.tcl 完全同构，只有一处不同：
#     RTL 文件列表里把 rtl_version4/ldpc_mvm.v 换成 rtl_version4_stub/ldpc_mvm.v
#  其余一切（其余 RTL 文件、xdc 约束文件、CE_DIV 宏、综合/实现策略）逐字节相同，
#  所以两个工程的功耗差只能来自 ldpc_mvm 内部的 249 个加法器与饱和逻辑。
#
#  约束文件是「复用」主脚本已经生成好的同名 xdc，不重新生成 —— 保证逐字节相同。
#
#  用法（cwd = LDPC_digital）：
#    & "E:\Vivado_2018.3\Vivado\2018.3\bin\vivado.bat" -mode batch `
#        -source fpga\create_vivado_2018.3_v4_stub.tcl -tclargs ce4
#    （tier 取值与主脚本的档位一一对应：ce4 / ce2 / ce1 / clk36）
#
#  产物：
#    vivado_xc7a35t_v4_stub_<tier>/          ← 独立工程，不覆盖真版工程
#    vivado_xc7a35t_v4_stub_<tier>/timing_power_stub_<tier>_{power,util,timing}.rpt
#    .../ldpc_a35t_v4_stub_<tier>.runs/impl_1/ldpc_board_top_routed.dcp  ← 给 SAIF 用
#
#  不生成 bitstream（实验只需 routed.dcp），比主流程快约 1 分钟。
# ============================================================================

set TIER [expr {$argc > 0 ? [lindex $argv 0] : "ce4"}]

# ---- 档位 → (CE_DIV 宏, 工程 tag, 主脚本生成的 xdc 名) ----
array set CE_DIV_OF {ce4 4 ce2 2 ce1 1 clk36 1}
array set TAG_OF    {ce4 ce4 ce2 ce2 ce1 ce1 clk36 clk36.0}
if {![info exists CE_DIV_OF($TIER)]} {
    error "tier must be ce4 / ce2 / ce1 / clk36 (got: $TIER)"
}
set CE_DIV $CE_DIV_OF($TIER)
set main_tag $TAG_OF($TIER)

set script_dir  [file normalize [file dirname [info script]]]
set digital_dir [file normalize [file join $script_dir ..]]
set proj_dir    [file normalize [file join $digital_dir vivado_xc7a35t_v4_stub_$TIER]]
set rtl_dir     [file normalize [file join $digital_dir rtl_version4]]
set stub_dir    [file normalize [file join $digital_dir rtl_version4_stub]]

# ---- 复用主脚本生成的约束文件（逐字节相同 = 公平对照的前提）----
set mcp_xdc [file join $script_dir ax7035_v4_$main_tag.xdc]
set clk_xdc [file join $script_dir ax7035_v4.xdc]
if {$TIER eq "clk36"} {
    set clk_xdc [file join $script_dir ax7035_v4_clk36.0_clk.xdc]
}
foreach f [list $mcp_xdc $clk_xdc] {
    if {![file exists $f]} {
        error "missing constraint file: $f  (run create_vivado_2018.3_v4.tcl first)"
    }
}

# ---- RTL 文件列表：排除真版 mvm，换成 stub ----
set v_files [lsearch -all -inline -not [glob -directory $rtl_dir *.v] *ldpc_mvm.v]
set stub_file [file join $stub_dir ldpc_mvm.v]
if {![file exists $stub_file]} {
    error "missing stub RTL: $stub_file"
}
puts "RTL_FILES=[llength $v_files] (+1 stub)"
puts "STUB_REPLACES=[file join $rtl_dir ldpc_mvm.v]"

file mkdir $proj_dir
create_project ldpc_a35t_v4_stub_$TIER $proj_dir -part xc7a35tfgg484-1 -force

set_property target_language Verilog [current_project]
set_property simulator_language Verilog [current_project]

# CE_DIV 宏必须与真版一致，否则生成出的 ce 计数器分频比不同
set_property verilog_define [list CE_DIV=$CE_DIV] [current_fileset]

add_files -norecurse $v_files
add_files -norecurse $stub_file
add_files -norecurse [glob -directory $rtl_dir *.vh]
set_property include_dirs $rtl_dir [current_fileset]
foreach vh [glob -directory $rtl_dir *.vh] {
    set_property file_type {Verilog Header} [get_files $vh]
}

add_files -fileset constrs_1 -norecurse $clk_xdc
add_files -fileset constrs_1 -norecurse $mcp_xdc
set_property top ldpc_board_top [current_fileset]
update_compile_order -fileset sources_1

puts "PROJECT=[file join $proj_dir ldpc_a35t_v4_stub_$TIER.xpr]"
puts "TOP=ldpc_board_top PART=xc7a35tfgg484-1 TIER=$TIER CE_DIV=$CE_DIV STUB=1"

launch_runs synth_1 -jobs 4
wait_on_run synth_1
puts "SYNTH_STATUS=[get_property STATUS [get_runs synth_1]]"
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "synth_1 did not finish"
}

# 只跑到布线（SAIF 需要 routed.dcp），不写 bitstream
launch_runs impl_1 -to_step route_design -jobs 4
wait_on_run impl_1
puts "IMPL_STATUS=[get_property STATUS [get_runs impl_1]]"
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "impl_1 did not finish"
}

open_run impl_1
set wns [get_property SLACK [get_timing_paths -delay_type max]]
puts "TIER=$TIER STUB=1 WNS=$wns"

set rpt [file join $proj_dir timing_power_stub_$TIER]
report_timing_summary -file ${rpt}_timing.rpt
report_utilization  -file ${rpt}_util.rpt
report_utilization -hierarchical -file ${rpt}_util_hier.rpt
report_power        -file ${rpt}_power.rpt
puts "REPORTS=${rpt}_*.rpt"

set dcp [file join $proj_dir ldpc_a35t_v4_stub_$TIER.runs impl_1 ldpc_board_top_routed.dcp]
if {[file exists $dcp]} {
    puts "ROUTED_DCP=$dcp"
} else {
    error "routed.dcp not generated: $dcp"
}
puts "STUB_PROJECT_DONE"
