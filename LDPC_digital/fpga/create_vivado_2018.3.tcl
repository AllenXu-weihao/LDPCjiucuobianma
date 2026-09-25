# Create / compile LDPC Artix-7 project in Vivado 2018.3
# cwd should be LDPC_digital when calling:
#   vivado -mode batch -source fpga/create_vivado_2018.3.tcl

set script_dir [file normalize [file dirname [info script]]]
set digital_dir [file normalize [file join $script_dir ..]]
set proj_dir   [file join $digital_dir vivado_xc7a35t]
set rtl_dir    [file join $digital_dir rtl]

file mkdir $proj_dir
create_project ldpc_a35t $proj_dir -part xc7a35tfgg484-1 -force

set_property target_language Verilog [current_project]
set_property simulator_language Verilog [current_project]

add_files -norecurse [glob -directory $rtl_dir *.v]
add_files -norecurse [glob -directory $rtl_dir *.vh]
set_property include_dirs $rtl_dir [current_fileset]
foreach vh [glob -directory $rtl_dir *.vh] {
    set_property file_type {Verilog Header} [get_files $vh]
}

add_files -fileset constrs_1 -norecurse [file join $script_dir ax7035.xdc]
set_property top ldpc_board_top [current_fileset]
update_compile_order -fileset sources_1

puts "PROJECT=[file join $proj_dir ldpc_a35t.xpr]"
puts "TOP=ldpc_board_top PART=xc7a35tfgg484-1"

set do_impl 0
if {[info exists ::env(RUN_IMPL)] && $::env(RUN_IMPL) eq "1"} {
    set do_impl 1
}

if {$do_impl} {
    launch_runs synth_1 -jobs 4
    wait_on_run synth_1
    puts "SYNTH_STATUS=[get_property STATUS [get_runs synth_1]]"
    if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
        error "synth_1 did not finish"
    }
    launch_runs impl_1 -to_step write_bitstream -jobs 4
    wait_on_run impl_1
    puts "IMPL_STATUS=[get_property STATUS [get_runs impl_1]]"
    set bit [file join $proj_dir ldpc_a35t.runs impl_1 ldpc_board_top.bit]
    if {[file exists $bit]} {
        puts "BITSTREAM=$bit"
    } else {
        error "bitstream not generated"
    }
}
