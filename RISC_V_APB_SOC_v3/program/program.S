# ============================================================
# Chuong trinh test SoC RISC-V + APB  (chi dung ADDI/LW/SW/BEQ/BNE)
# Memory map:  GPIO  0x100 (DATA +0x00, DIR +0x04)
#              UART  0x200 (TX   +0x00, STATUS +0x04 : bit0 = busy)
#              TIMER 0x300 (LOAD +0x00, VALUE +0x04, CTRL +0x08, STATUS +0x0C)
# ============================================================
start:
    addi x1, x0, 0x100        # x1 = GPIO base
    addi x2, x0, 0x200        # x2 = UART base
    addi x3, x0, 0x300        # x3 = TIMER base

    # ---- Test 1: GPIO ghi ----
    addi x4, x0, 0xA5
    sw   x4, 0(x1)            # gpio_out = 0xA5

    # ---- Test 2: GPIO doc gpio_in roi ghi lai ----
    lw   x5, 0(x1)            # x5 = gpio_in (testbench dat 0x3C)
    sw   x5, 0(x1)            # gpio_out = 0x3C

    # ---- Test 3: Timer (load=20, enable + irq_enable) ----
    addi x6, x0, 20
    sw   x6, 0(x3)            # LOAD = 20
    addi x6, x0, 3
    sw   x6, 8(x3)            # CTRL = enable | irq_enable

    # ---- Test 4: UART gui "HI!" (poll busy truoc khi gui ky tu ke tiep) ----
    addi x7, x0, 0x48         # 'H'
    sw   x7, 0(x2)
w1: lw   x8, 4(x2)
    bne  x8, x0, w1
    addi x7, x0, 0x49         # 'I'
    sw   x7, 0(x2)
w2: lw   x8, 4(x2)
    bne  x8, x0, w2
    addi x7, x0, 0x21         # '!'
    sw   x7, 0(x2)
w3: lw   x8, 4(x2)
    bne  x8, x0, w3

    # ---- Test 5: cho timer het gio (STATUS bit0 = 1) ----
w4: lw   x9, 12(x3)
    beq  x9, x0, w4
    sw   x0, 8(x3)            # tat timer + irq
    addi x10, x0, 1
    sw   x10, 12(x3)          # xoa co timeout

    # ---- Xong: gpio_out = 0xFF roi dung lai ----
    addi x11, x0, 0xFF
    sw   x11, 0(x1)
end: beq x0, x0, end          # nhay ve chinh no = halt
