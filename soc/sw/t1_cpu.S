# TEST 1: chi CPU + RAM (khong APB). Kiem tra ALU, nhanh lui, load/store.
        addi x1, x0, 0          # sum = 0
        addi x2, x0, 1          # i = 1
        addi x3, x0, 11
loop:   add  x1, x1, x2         # sum += i
        addi x2, x2, 1
        bne  x2, x3, loop       # nhay lui (offset am)
        addi x4, x0, 256        # dia chi RAM 0x100
        sw   x1, 0(x4)          # RAM[0x100] = 55
        lw   x5, 0(x4)          # x5 = 55
        addi x6, x0, -1
        sb   x6, 8(x4)          # RAM[0x108] = 0xFF
        lbu  x7, 8(x4)          # x7 = 0x000000FF
        lb   x8, 8(x4)          # x8 = 0xFFFFFFFF
        slt  x9, x6, x2         # (-1 < 11) co dau = 1
        sltu x10, x6, x2        # (0xFFFFFFFF < 11) khong dau = 0
        lui  x11, 0x12345       # x11 = 0x12345000
done:   jal  x0, done
