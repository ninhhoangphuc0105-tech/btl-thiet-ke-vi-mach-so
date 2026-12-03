# ===== CHAY LIEN TIEP TAT CA TESTBENCH VA IN BANG TOM TAT (ban v3, core pipeline) =====
# Dung sau khi da tao project bang create_project.tcl (project dang mo trong Vivado):
#     source {C:/RISC_V_APB_SOC_v3/scripts/run_all_tests.tcl}
# Chiu duoc loi "xsim failed / Spawn failed" ngau nhien cua Vivado tren Windows:
# chi can log co dong "$finish called" thi testbench duoc coi la da chay xong.
set tbs {tb_soc tb_core_full tb_core_random tb_alu tb_alu_edge tb_control_unit tb_extend tb_hazard_unit
         tb_pc tb_regfile tb_apb_decoder tb_apb_master tb_gpio tb_gpio_pattern tb_timer tb_uart}

set logfile [file join [get_property DIRECTORY [current_project]] "[current_project].sim" sim_1 behav xsim simulate.log]
set summary {}
set original_top [get_property top [get_filesets sim_1]]

proc read_log {f} {
    set txt ""
    if {![catch {set fh [open $f r]}]} { set txt [read $fh]; close $fh }
    return $txt
}

foreach tb $tbs {
    puts "\n################ $tb ################"
    catch {close_sim -force}
    set_property top $tb [get_filesets sim_1]
    update_compile_order -fileset sim_1

    set finished 0
    set txt ""
    for {set try 1} {$try <= 3 && !$finished} {incr try} {
        # Cuoc chay moi phai tao log moi.
        file delete -- $logfile
        catch {launch_simulation} err
        set txt [read_log $logfile]
        if {[string match {*$finish called*} $txt]} { set finished 1 } else {
            puts ">>> lan $try chua xong ($err), thu lai..."
            catch {close_sim -force}
            if {$try < 3} { after 1000 }
        }
    }

    set npass 0
    set nfail 0
    foreach line [split $txt "\n"] {
        if {[regexp {Common 17-39|USF-XSim-62|Vivado 12-4473|Spawn failed} $line]} { continue }
        if {[regexp -nocase {FAILED|LOI |ERROR} $line]} { incr nfail }
        if {[regexp {PASSED} $line]} { incr npass }
    }
    set status [expr {$finished && $npass > 0 && $nfail == 0 ? "PASS" : "FAIL"}]
    lappend summary [list $tb $npass $nfail $status]
    catch {close_sim -force}
}
set_property top $original_top [get_filesets sim_1]
update_compile_order -fileset sim_1

puts "\n================ TOM TAT ================"
puts [format "%-20s %8s %8s %10s" "testbench" "PASSED" "FAIL/LOI" "ket qua"]
set passed 0
foreach r $summary {
    puts [format "%-20s %8s %8s %10s" {*}$r]
    if {[lindex $r 3] eq "PASS"} { incr passed }
}
puts "$passed/[llength $tbs] testbench PASS"
