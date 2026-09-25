# Version 3 XSim bit-exact simulation project (separate from synth project
# vivado_xc7a35t_v3, does not touch it).
# cwd: LDPC_digital
#   vivado -mode batch -source fpga/create_vivado_2018.3_v3_sim.tcl
# 前置: python sim_v3/tb_prep_xsim.py   (生成 tb_frame_data.vh + tb_golden_xsim.csv)
# 之后: python sim_v3/tb_check_xsim.py  (RTL vs 金标逐位比对)

set script_dir  [file normalize [file dirname [info script]]]
set digital_dir [file normalize [file join $script_dir ..]]
set proj_dir    [file join $digital_dir vivado_xc7a35t_v3_sim]
set rtl_dir     [file normalize [file join $digital_dir rtl_version3]]
set sim_dir     [file normalize [file join $digital_dir sim_v3]]

# 前置检查: 金标与帧数据必须已生成
set frame_vh [file join $sim_dir tb_frame_data.vh]
set golden   [file join $sim_dir tb_golden_xsim.csv]
if {![file exists $frame_vh] || ![file exists $golden]} {
    error "缺少 $frame_vh 或 $golden —— 先运行: python sim_v3/tb_prep_xsim.py"
}

file mkdir $proj_dir
create_project ldpc_v3_sim $proj_dir -part xc7a35tfgg484-1 -force

set_property target_language Verilog [current_project]
set_property simulator_language Verilog [current_project]

# ---- RTL 源 (与综合工程同一套 rtl_version3) ----
add_files -norecurse [glob -directory $rtl_dir *.v]
add_files -norecurse [glob -directory $rtl_dir *.vh]
foreach vh [glob -directory $rtl_dir *.vh] {
    set_property file_type {Verilog Header} [get_files $vh]
}
set_property include_dirs [list $rtl_dir $sim_dir] [current_fileset]

# ---- 仿真文件 ----
add_files -fileset sim_1 -norecurse [file join $sim_dir tb_ldpc_v3_bitexact.v]
set_property include_dirs [list $rtl_dir $sim_dir] [get_filesets sim_1]
set_property top tb_ldpc_v3_bitexact [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {-all} -objects [get_filesets sim_1]
update_compile_order -fileset sim_1

puts "SIM-PROJECT=[file join $proj_dir ldpc_v3_sim.xpr]"
puts "SIM-TOP=tb_ldpc_v3_bitexact  FRAMES_VH=$frame_vh"

# ---- 跑行为仿真直到 $finish ----
launch_simulation
run -all
close_sim -force

# ---- 把 xsim_results.csv 拷回 sim_v3 ----
set src [file join $proj_dir ldpc_v3_sim.sim sim_1 behav xsim xsim_results.csv]
set dst [file join $sim_dir xsim_results.csv]
if {[file exists $src]} {
    file copy -force $src $dst
    puts "RESULTS=$dst"
    puts "NEXT: python sim_v3/tb_check_xsim.py"
} else {
    error "仿真输出未找到: $src (检查 TB 是否 $finish 且无编译错误)"
}

close_project
puts "SIM-DONE"
