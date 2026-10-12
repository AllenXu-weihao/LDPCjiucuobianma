# ============================================================================
#  MVM-stub 差值实验 · SAIF 步骤 1/3 —— 从「stub 工程」导出功能仿真网表
# ----------------------------------------------------------------------------
#  与 sim_v4/saif/export_funcsim_v4.tcl 同构，只有两处不同：
#    · 指向 stub 工程目录 vivado_xc7a35t_v4_stub_<tier>
#    · 产物写在本目录（sim_v4/saif/stub/），不覆盖真版的网表
#
#  用法（cwd = LDPC_digital）：
#    vivado -mode batch -source sim_v4\saif\stub\export_funcsim_stub.tcl -tclargs ce4
#
#  产物：
#    sim_v4/saif/stub/ldpc_board_top_v4_stub_funcsim.v   ← 给 xsim 的网表
#    sim_v4/saif/stub/saif_hier_v4.vh                    ← 探测出的寄存器层次名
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
if {![file exists $dcp]} {
    error "找不到 stub 工程实现后检查点: $dcp\n（先跑 fpga/create_vivado_2018.3_v4_stub.tcl）"
}

set out [file join $script_dir ldpc_board_top_v4_stub_funcsim.v]

puts "==== MVM-stub 步骤 1/3：导出 funcsim 网表（tier = $TIER）===="
open_checkpoint $dcp
write_verilog -mode funcsim -force $out
close_design
puts "FUNCSIM=$out"

# ---- 探测消抖计数器在网表里的真实名（TB 用 `ifdef 选择）----
set fh [open $out r]; set txt [read $fh]; close $fh
set has_reg  [string match "*db_cnt_reg*" $txt]
set has_orig [string match "*db_cnt*" $txt]

set vh [open [file join $script_dir saif_hier_v4.vh] w]
puts $vh "// 自动生成 by export_funcsim_stub.tcl —— 请勿手改"
puts $vh "// 用途：funcsim 网表里寄存器常被改名加 _reg 后缀，TB 需按实际名 force。"
if {$has_reg} {
    puts $vh "`define DB_CNT_IS_REG 1"
    set sig "db_cnt_reg"
} elseif {$has_orig} {
    puts $vh "// (探测到网表保留了原名 db_cnt)"
    set sig "db_cnt"
} else {
    set sig "NOT_FOUND"
    puts $vh "// !! 网表里既没有 db_cnt 也没有 db_cnt_reg"
}
close $vh
puts "DB_CNT_SIG=$sig"
if {$sig eq "NOT_FOUND"} {
    puts "!! 警告：找不到消抖计数器，TB 的 force 会失败。"
}
puts "EXPORT_DONE"
