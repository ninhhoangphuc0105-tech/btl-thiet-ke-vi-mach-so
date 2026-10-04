# TEST 2: GPIO + Timer + UART qua APB, kiem tra stall va dia chi khong ton tai.
        lui  x5, 0x40000        # GPIO = 0x40000000
        addi x6, x0, 0x5A
        sw   x6, 0(x5)          # GPIO_OUT = 0x5A
        lw   x7, 0(x5)          # x7 = 0x5A (doc lai)
        lw   x8, 4(x5)          # x8 = gpio_in (TB dat 0xA5)

        lui  x9, 0x40002        # TIMER = 0x40002000
        addi x6, x0, 64
        sw   x6, 4(x9)          # COMPARE = 64
        addi x6, x0, 1
        sw   x6, 8(x9)          # bat timer
        lw   x10, 0(x9)         # count lan 1
        addi x12, x0, 40
dly:    addi x12, x12, -1
        bne  x12, x0, dly       # tre ~80 chu ky
        lw   x13, 0(x9)         # count lan 2 (phai lon hon lan 1)

        lui  x11, 0x40001       # UART = 0x40001000
        addi x6, x0, 0x41       # 'A'
        sw   x6, 0(x11)
        addi x6, x0, 0x42       # 'B'
        sw   x6, 0(x11)         # UART dang ban -> PREADY=0 -> CPU STALL nhieu chu ky
        addi x6, x0, 0x43       # 'C'
poll:   lw   x14, 4(x11)        # doc STATUS
        andi x14, x14, 1
        bne  x14, x0, poll      # cho het busy
        sw   x6, 0(x11)         # gui 'C'

        lui  x16, 0x40009       # dia chi KHONG co slave
        addi x17, x0, 0x77
        sw   x17, 0(x16)        # khong duoc lam CPU treo
        lw   x18, 0(x16)        # doc ra 0

        addi x15, x0, 0x123
        addi x4, x0, 512
        sw   x15, 0(x4)         # co bao hoan thanh: RAM[0x200] = 0x123
done:   jal  x0, done
