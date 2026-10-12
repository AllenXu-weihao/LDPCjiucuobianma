# ============================================================================
#  v4 SAIF 回注 · 步骤 1/3 —— 从实现后检查点导出「功能仿真网表」
# ----------------------------------------------------------------------------
#  为什么要这一步：
#    read_saif 是按「层次名」把 SAIF 里的翻转率匹配到实现后网表上的。
#    先用 write_verilog -mode funcsim 从同一个 routed.dcp 导出网表再去仿真，
#    层次名与 dcp 天然一致 —— v3 时代这样做到 100% (33573/33573) 匹配、置信度 High。
#    若直接拿 RTL 仿真出的 SAIF 去反标，名字对不上，匹配率会惨不忍睹。
#
#  用法（cwd = LDPC_digital）：
#    & "E:\Vivado_2018.3\Vivado\2018.3\bin\vivado.bat" -mode batch -source sim_v4\saif\export_funcsim_v4.tcl
#    可选第 1 个参数选档位：ce4（默认）/ ce2 / ce1 / clk36
#
#  产物：
#    sim_v4/saif/ldpc_board_top_v4_funcsim.v   ← 给 xsim 仿真的网表
#    sim_v4/saif/saif_hier_v4.vh               ← 自动探测出的寄存器层次名（给 TB 用）
# ============================================================================

set script_dir  [file normalize [file dirname [info script]]]
set digital_dir [file normalize [file join $script_dir .. ..]]

# ---- 档位 → 「工程目录 / run 目录」映射（四档都支持）----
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

set dcp [file join $digital_dir $PROJ($TIER) $RUN($TIER).runs impl_1 ldpc_board_top_routed.dcp]
if {![file exists $dcp]} {
    error "找不到实现后检查点: $dcp"
}

set out [file join $script_dir ldpc_board_top_v4_funcsim.v]

puts "==== SAIF 步骤 1/3：导出 funcsim 网表（档位 = $TIER）===="
open_checkpoint $dcp
write_verilog -mode funcsim -force $out
close_design
puts "FUNCSIM=$out"

# ---------------------------------------------------------------------------
#  探测消抖计数器在 funcsim 网表里的真实名
#  Vivado 写出的网表通常把 reg 改名为 xxx_reg，TB 里 force 必须用实际名。
#  这里自动探测并写成 `define，TB 用 `ifdef 选择，避免手工改 TB。
# ---------------------------------------------------------------------------
set fh [open $out r]; set txt [read $fh]; close $fh
set has_reg  [string match "*db_cnt_reg*" $txt]
set has_orig [string match "*db_cnt*" $txt]

set vh [open [file join $script_dir saif_hier_v4.vh] w]
puts $vh "// 自动生成 by export_funcsim_v4.tcl —— 请勿手改"
puts $vh "// 用途：funcsim 网表里寄存器常被改名加 _reg 后缀，"
puts $vh "//       TB 需要按网表里的实际名去 force 消抖计数器。"
if {$has_reg} {
    puts $vh "`define DB_CNT_IS_REG 1"
    set sig "db_cnt_reg"
} elseif {$has_orig} {
    puts $vh "// (探测到网表保留了原名 db_cnt，无需 _reg 别名)"
    set sig "db_cnt"
} else {
    set sig "NOT_FOUND"
    puts $vh "// !! 网表里既没有 db_cnt 也没有 db_cnt_reg —— force 目标不存在"
}
close $vh

puts "DB_CNT_SIG=$sig"
if {$sig eq "NOT_FOUND"} {
    puts "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
    puts "!! 警告：funcsim 网表里找不到消抖计数器（可能被优化掉了）。"
    puts "!!       TB 的 force 会失败。可选办法："
    puts "!!         a) 给 xelab 加 -d LONG_WINDOW 让激励走 UART 路径；或"
    puts "!!         b) 改 TB 直接喂一帧 UART（见 README「激励备选方案」）。"
    puts "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
}
puts "HIER_VH=[file join $script_dir saif_hier_v4.vh]"
puts "NEXT: run_saif_v4_all.bat 的步骤 2（xvlog/xelab/xsim 录 SAIF）"
puts "EXPORT_DONE"
