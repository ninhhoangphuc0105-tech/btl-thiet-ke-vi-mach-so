# SoC RISC-V RV32I don chu ky + Stall + APB (GPIO, UART, Timer)

Xay tu core goc (`rtl.zip`). Chay thu: `cd sim && ./run.sh` (can iverilog + python3).

## Cau truc
rtl/core   alu, control, sextend, reg_file, P_C, green, orange, cpu_core (=master goc)
rtl/mem    inst_mem (ROM 4KB), data_mem (RAM 128KB)
rtl/bus    apb_master (FSM IDLE/SETUP/ACCESS + stall), apb_decoder
rtl/periph apb_gpio, apb_uart, apb_timer
rtl/soc_top.sv   noi tat ca
tb/tb_soc.sv     testbench tu kiem (+PROG=<file.mem> +TEST=cpu|apb)
sw/              asm.py (assembler nho), t1_cpu.S, t2_apb.S
docs/            wave1_apb_gpio.png, wave2_uart_stall.png

## Ban do dia chi (GIA DINH - sua neu de bai quy dinh khac)
Lenh : PC reset 0xBFC0_0000 (nhu core goc), inst_mem 4 KB
RAM  : 0x0000_0000 - 0x0001_FFFF (nhu core goc)
GPIO : 0x4000_0000  +0 DATA_OUT  +4 DATA_IN
UART : 0x4000_1000  +0 TXDATA    +4 STATUS[0]=busy
TIMER: 0x4000_2000  +0 COUNT  +4 COMPARE  +8 CTRL[0]=enable
Truy cap ngoai vi chi dung lw/sw (word).

## Co che stall
apb_master.stall = req && !done  (done = state==ACCESS && PREADY)
 - P_C: giu nguyen khi stall
 - reg_file: WE3 = RegWrite & ~stall      (cpu_core)
 - data_mem: WE  = MemWrite & ~is_apb & ~stall   (soc_top)
Zero-wait: 3 chu ky/giao dich (CPU stall 2 chu ky). UART ban: stall den khi PREADY=1.
