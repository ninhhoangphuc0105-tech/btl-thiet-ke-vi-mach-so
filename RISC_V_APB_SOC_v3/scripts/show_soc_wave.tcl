# Vivado sources this file after its default XSim commands.
if {[llength [get_objects -quiet /tb_soc/dut/PSEL]]} {
    set wave_file [file normalize [file join [file dirname [info script]] .. waves tb_soc.wcfg]]
    set previous_wave [current_wave_config]
    open_wave_config $wave_file
    if {$previous_wave ne "" && $previous_wave ne [current_wave_config]} {
        close_wave_config $previous_wave
    }
}
