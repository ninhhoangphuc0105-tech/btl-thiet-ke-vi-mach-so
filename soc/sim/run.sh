#!/bin/bash
# Chay tu thu muc sim/:   ./run.sh        (can iverilog; dung ModelSim/Vivado thi xem README)
set -e
python3 ../sw/asm.py ../sw/t1_cpu.S && python3 ../sw/asm.py ../sw/t2_apb.S
cp ../sw/t1_cpu.mem ../sw/t2_apb.mem .
iverilog -g2012 -o soc.out ../rtl/core/*.sv ../rtl/mem/*.sv ../rtl/bus/*.v ../rtl/periph/*.v ../rtl/soc_top.sv ../tb/tb_soc.sv 2>&1 | grep -v "constant selects" || true
vvp soc.out +PROG=t1_cpu.mem +TEST=cpu | grep -v "Not enough words"
vvp soc.out +PROG=t2_apb.mem +TEST=apb | grep -v "Not enough words"     # soc.vcd = waveform cua test nay
python3 ../sw/plot_wave.py                                              # tuy chon: ve PNG vao docs/
