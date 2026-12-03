# Mo RISC_V_APB_SOC.xpr. Chi source script nay khi can tao lai project.
set root [file normalize [file join [file dirname [info script]] ..]]
set project_file [file join $root RISC_V_APB_SOC.xpr]
if {[llength [get_projects -quiet]]} {
    error "Dong project hien tai truoc khi chay create_project.tcl."
}
if {[file exists $project_file]} {
    open_project $project_file
    return
}

create_project -force RISC_V_APB_SOC $root -part xc7k70tfbv676-1
set_property target_simulator XSim [current_project]
set_property simulator_language Mixed [current_project]

foreach dir {core apb peripheral memory} {
    add_files -fileset sources_1 [lsort [glob -directory [file join $root rtl $dir] *.sv]]
}
add_files -fileset sources_1 [list [file join $root rtl soc_top.sv]]
set_property top soc_top [get_filesets sources_1]

set sim [get_filesets sim_1]
add_files -fileset $sim [lsort [glob -directory [file join $root tb] *.sv]]
set rom_file [file join $root program program.mem]
add_files -fileset $sim [list $rom_file]
set_property file_type {Memory Initialization Files} [get_files [list $rom_file]]
set_property top tb_soc $sim
set_property xsim.simulate.runtime {300us} $sim
set_property xsim.elaborate.debug_level all $sim
set_property xsim.simulate.log_all_signals true $sim

add_files -fileset utils_1 [list [file join $root program program.S]]
add_files -fileset $sim [list [file join $root scripts show_soc_wave.tcl]]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Mo project: $project_file"
