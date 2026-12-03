#!/usr/bin/env python3
"""rv.py - bo ma hoa lenh + mo hinh tham chieu (golden model) RV32I rut gon.

Dung boi gen_core_tests.py de sinh testbench tu cham diem cho core pipeline.
Mo hinh tham chieu giai ma truc tiep tu MA MAY (khong dung lai bo ma hoa) nen
doc lap voi RTL cua core: neu RTL va mo hinh khac nhau thi mot trong hai co loi.

Tap lenh ho tro (khop voi RTL):
  LUI, JAL, JALR, BEQ/BNE/BLT/BGE/BLTU/BGEU, LW, SW,
  ADDI/SLTI/SLTIU/XORI/ORI/ANDI/SLLI/SRLI/SRAI,
  ADD/SUB/SLL/SLT/SLTU/XOR/SRL/SRA/OR/AND
KHONG co: AUIPC, LB/LH/SB/SH (APB khong co byte-enable), FENCE, ECALL, CSR.
"""
M = 0xFFFFFFFF


def sx(v, bits=32):
    v &= (1 << bits) - 1
    return v - (1 << bits) if (v >> (bits - 1)) & 1 else v


# ---------------------------------------------------------------- ma hoa
def R(f7, f3, rd, rs1, rs2):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | 0x33


def I(op, f3, rd, rs1, imm):
    assert -2048 <= imm < 2048, imm
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def S(f3, rs1, rs2, imm):
    assert -2048 <= imm < 2048, imm
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 31) << 7) | 0x23


def B(f3, rs1, rs2, imm):
    assert imm % 2 == 0 and -4096 <= imm < 4096, imm
    imm &= 0x1FFF
    return ((((imm >> 12) & 1) << 31) | (((imm >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15)
            | (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | 0x63)


def U(op, rd, imm20):
    return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | op


def J(rd, imm):
    assert imm % 2 == 0 and -(1 << 20) <= imm < (1 << 20), imm
    imm &= 0x1FFFFF
    return ((((imm >> 20) & 1) << 31) | (((imm >> 1) & 0x3FF) << 21) | (((imm >> 11) & 1) << 20)
            | (((imm >> 12) & 0xFF) << 12) | (rd << 7) | 0x6F)


RF3 = {'add': 0, 'sub': 0, 'sll': 1, 'slt': 2, 'sltu': 3, 'xor': 4, 'srl': 5, 'sra': 5, 'or': 6, 'and': 7}
IF3 = {'addi': 0, 'slti': 2, 'sltiu': 3, 'xori': 4, 'ori': 6, 'andi': 7}
BF3 = {'beq': 0, 'bne': 1, 'blt': 4, 'bge': 5, 'bltu': 6, 'bgeu': 7}


def r_(m, rd, rs1, rs2):
    return (f"{m:<4} x{rd},x{rs1},x{rs2}", R(0x20 if m in ('sub', 'sra') else 0, RF3[m], rd, rs1, rs2))


def i_(m, rd, rs1, imm):
    if m in IF3:
        return (f"{m:<4} x{rd},x{rs1},{imm}", I(0x13, IF3[m], rd, rs1, imm))
    if m == 'slli':
        return (f"slli x{rd},x{rs1},{imm}", I(0x13, 1, rd, rs1, imm & 31))
    if m == 'srli':
        return (f"srli x{rd},x{rs1},{imm}", I(0x13, 5, rd, rs1, imm & 31))
    if m == 'srai':
        return (f"srai x{rd},x{rs1},{imm}", I(0x13, 5, rd, rs1, (imm & 31) | 0x400))
    raise KeyError(m)


def lw(rd, rs1, imm):  return (f"lw   x{rd},{imm}(x{rs1})", I(0x03, 2, rd, rs1, imm))
def sw(rs2, rs1, imm): return (f"sw   x{rs2},{imm}(x{rs1})", S(2, rs1, rs2, imm))
def br(m, rs1, rs2, imm): return (f"{m:<4} x{rs1},x{rs2},{imm:+d}", B(BF3[m], rs1, rs2, imm))
def lui(rd, imm20):    return (f"lui  x{rd},0x{imm20 & 0xFFFFF:X}", U(0x37, rd, imm20))
def jal(rd, imm):      return (f"jal  x{rd},{imm:+d}", J(rd, imm))
def jalr(rd, rs1, imm): return (f"jalr x{rd},{imm}(x{rs1})", I(0x67, 0, rd, rs1, imm))
def halt():            return ("beq  x0,x0,0   (halt)", B(0, 0, 0, 0))
def nop():             return ("nop", I(0x13, 0, 0, 0, 0))


# ------------------------------------------------------------ mo hinh
class Model:
    """Chay chuong trinh (list cac tu 32 bit) den khi gap lenh tu nhay ve chinh no."""

    def __init__(self, mem_init):
        self.reg = [0] * 32
        self.mem = dict(mem_init)          # chi so tu -> gia tri
        self.tx = []                       # (is_write, byte_addr, wdata) theo thu tu
        self.pc = 0
        self.steps = 0

    def rd(self, r):
        return 0 if r == 0 else self.reg[r]

    def wr(self, r, v):
        if r:
            self.reg[r] = v & M

    def run(self, prog, max_steps=5000):
        while True:
            idx = self.pc // 4
            w = prog[idx] if idx < len(prog) else 0x13
            op = w & 0x7F
            rd_ = (w >> 7) & 31
            f3 = (w >> 12) & 7
            r1 = (w >> 15) & 31
            r2 = (w >> 20) & 31
            f7 = w >> 25
            a, b = self.rd(r1), self.rd(r2)
            npc = self.pc + 4
            if op == 0x33:
                sh = b & 31
                if f3 == 0:   v = (a - b) if f7 == 0x20 else (a + b)
                elif f3 == 1: v = a << sh
                elif f3 == 2: v = int(sx(a) < sx(b))
                elif f3 == 3: v = int(a < b)
                elif f3 == 4: v = a ^ b
                elif f3 == 5: v = (sx(a) >> sh) if f7 == 0x20 else (a >> sh)
                elif f3 == 6: v = a | b
                else:         v = a & b
                self.wr(rd_, v)
            elif op == 0x13:
                imm = sx(w >> 20, 12) & M
                sh = (w >> 20) & 31
                if f3 == 0:   v = a + imm
                elif f3 == 1: v = a << sh
                elif f3 == 2: v = int(sx(a) < sx(imm))
                elif f3 == 3: v = int(a < imm)
                elif f3 == 4: v = a ^ imm
                elif f3 == 5: v = (sx(a) >> sh) if (w >> 30) & 1 else (a >> sh)
                elif f3 == 6: v = a | imm
                else:         v = a & imm
                self.wr(rd_, v)
            elif op == 0x37:
                self.wr(rd_, w & 0xFFFFF000)
            elif op == 0x03:
                assert f3 == 2, "chi ho tro LW"
                addr = (a + (sx(w >> 20, 12) & M)) & M
                assert addr % 4 == 0 and addr < 1024, hex(addr)
                self.tx.append((0, addr, 0))
                self.wr(rd_, self.mem.get(addr >> 2, 0))
            elif op == 0x23:
                assert f3 == 2, "chi ho tro SW"
                imm = sx(((w >> 25) << 5) | ((w >> 7) & 31), 12) & M
                addr = (a + imm) & M
                assert addr % 4 == 0 and addr < 1024, hex(addr)
                self.tx.append((1, addr, b))
                self.mem[addr >> 2] = b
            elif op == 0x63:
                imm = sx(((w >> 31) << 12) | (((w >> 7) & 1) << 11) | (((w >> 25) & 0x3F) << 5)
                         | (((w >> 8) & 0xF) << 1), 13)
                t = {0: a == b, 1: a != b, 4: sx(a) < sx(b), 5: sx(a) >= sx(b), 6: a < b, 7: a >= b}[f3]
                if t:
                    npc = (self.pc + imm) & M
                if npc == self.pc:
                    return self
            elif op == 0x6F:
                imm = sx(((w >> 31) << 20) | (((w >> 12) & 0xFF) << 12) | (((w >> 20) & 1) << 11)
                         | (((w >> 21) & 0x3FF) << 1), 21)
                self.wr(rd_, self.pc + 4)
                npc = (self.pc + imm) & M
            elif op == 0x67:
                imm = sx(w >> 20, 12) & M
                t = ((a + imm) & M) & ~3          # RTL xoa 2 bit thap
                self.wr(rd_, self.pc + 4)
                npc = t
            else:
                pass                               # opcode la -> NOP (giong RTL)
            self.pc = npc
            self.steps += 1
            assert self.steps < max_steps, "chuong trinh khong dung"
