#!/usr/bin/env python3
"""gen_core_tests.py - sinh 2 testbench tu cham diem cho core PIPELINE:

    tb/tb_core_full.sv    - chuong trinh DINH HUONG: forwarding, load-use, branch flush, JAL/JALR,
                            LUI, so sanh co dau, x0, thu tu bo nho, dich bit
    tb/tb_core_random.sv  - chuong trinh NGAU NHIEN (so sanh voi mo hinh tham chieu rv.py)

Gia tri mong doi (thanh ghi, bo nho, thu tu giao dich bus) do mo hinh Python rv.py tinh,
doc lap voi RTL. Moi chuong trinh duoc chay 3 lan:
    mode 0: bo nho tra loi ngay            (khong stall APB)
    mode 1: bo nho tre co dinh 3 chu ky    (stall APB dai)
    mode 2: bo nho tre ngau nhien 0..3     (stall APB bat thuong)

Dung:  python3 gen_core_tests.py <thu_muc_tb>
"""
import random
import sys
from rv import *

MEM_WORDS = 64                                   # vung RAM duoc kiem tra


def mem_init_word(i):
    return (i * 0x01000193 + 0xCAFE0000) & M


MEM_INIT = {i: mem_init_word(i) for i in range(256)}


# =============================================================== chuong trinh dinh huong
def directed():
    P = []

    P.append(("forward_alu  (EX/MEM va MEM/WB forwarding)", [
        i_('addi', 1, 0, 5),
        i_('addi', 2, 1, 3),          # x1 tu tang MEM
        r_('add', 3, 2, 1),           # x2 tu MEM, x1 tu WB
        r_('sub', 4, 3, 2),
        r_('xor', 5, 4, 3),
        r_('or', 6, 5, 4),
        r_('and', 7, 6, 5),
        r_('add', 8, 8, 7),
        r_('sll', 9, 7, 1),
        r_('sra', 10, 9, 2),
        i_('addi', 11, 10, -1),
        r_('add', 12, 11, 11),
        r_('add', 12, 12, 12),        # hai nguon cung thanh ghi vua ghi
        r_('sub', 13, 12, 12),
    ]))

    P.append(("load_use  (lw roi dung ngay, store data = ket qua lw, bne ngay sau lw)", [
        lw(1, 0, 0),
        r_('add', 2, 1, 1),           # load-use khoang cach 1
        lw(3, 0, 4),
        nop(),
        r_('add', 4, 3, 1),           # khoang cach 2
        lw(5, 0, 8),
        sw(5, 0, 16),                 # du lieu store la ket qua lw vua nap
        lw(6, 0, 16),                 # doc lai dung dia chi vua ghi
        i_('addi', 7, 6, 1),
        sw(7, 0, 20),
        lw(8, 0, 20),
        i_('addi', 9, 0, 0x40),
        sw(9, 0, 24),
        lw(10, 0, 24),
        br('bne', 10, 0, 8),          # bne NGAY sau lw: khong duoc sinh them giao dich APB
        i_('addi', 11, 0, 1),         # bi nhay qua
        i_('addi', 12, 0, 2),
        lw(13, 0, 28),
        br('beq', 13, 13, 8),         # beq ngay sau lw, luon re
        i_('addi', 14, 0, 3),         # bi nhay qua
        i_('addi', 15, 0, 4),
    ]))

    P.append(("branch_flush  (lenh sai duong khong duoc co tac dung)", [
        i_('addi', 1, 0, 1),
        br('beq', 1, 1, 12),          # re, nhay qua 2 lenh
        sw(1, 0, 0),                  # sai duong: STORE khong duoc xay ra
        br('beq', 0, 0, 8),           # sai duong: nhanh
        i_('addi', 2, 0, 7),          # dich cua beq thu nhat
        br('bne', 1, 1, 8),           # khong re
        i_('addi', 3, 0, 9),          # phai chay
        br('bne', 1, 0, 12),          # re
        lw(4, 0, 4),                  # sai duong: LOAD khong duoc xay ra
        i_('addi', 5, 0, 99),         # sai duong
        i_('addi', 6, 0, 11),
        i_('addi', 7, 0, 4),          # vong lap dem 4
        r_('add', 8, 8, 7),
        i_('addi', 7, 7, -1),
        br('bne', 7, 0, -8),          # nhay lui
        i_('addi', 9, 0, 5),
        br('beq', 9, 9, 8),           # re hai lan lien tiep
        i_('addi', 10, 0, 1),
        br('beq', 9, 9, 8),
        i_('addi', 11, 0, 1),
        i_('addi', 12, 0, 6),
    ]))

    P.append(("jumps  (JAL, JALR, goi ham/tra ve, LUI)", [
        i_('addi', 2, 0, 1),
        jal(1, 12),                   # goi ham tai idx 4
        i_('addi', 3, 0, 2),          # dia chi tra ve
        br('beq', 0, 0, 16),          # nhay qua ham
        i_('addi', 10, 0, 9),         # ham
        i_('addi', 10, 10, 1),
        jalr(0, 1, 0),                # tra ve
        i_('addi', 4, 0, 4),
        i_('addi', 5, 0, 44),         # 44 = dia chi lenh idx 11
        jalr(6, 5, 0),                # nhay toi idx 11, x6 = dia chi lenh ke tiep
        i_('addi', 7, 0, 77),         # bi nhay qua
        lui(8, 0x12345),
        i_('addi', 8, 8, 0x678),
        lui(9, 0xFFFFF),
        lui(0, 0x1),                  # ghi vao x0: bo qua
        jal(11, 8),                   # nhay qua 1 lenh
        i_('addi', 12, 0, 123),       # bi nhay qua
        i_('addi', 13, 0, 13),
    ]))

    P.append(("signed_compare  (slt/sltu/slti/sltiu va nhanh co dau / khong dau)", [
        i_('addi', 1, 0, -5),
        i_('addi', 2, 0, 3),
        r_('slt', 3, 1, 2),
        r_('sltu', 4, 1, 2),
        i_('slti', 5, 1, -4),
        i_('sltiu', 6, 1, -4),
        i_('slti', 7, 2, -1),
        i_('sltiu', 8, 2, -1),
        br('blt', 1, 2, 8),           # co dau: -5 < 3 -> re
        i_('addi', 9, 0, 1),          # bi nhay
        br('bge', 1, 2, 8),           # -5 >= 3 sai -> khong re
        i_('addi', 10, 0, 2),
        br('bltu', 1, 2, 8),          # 0xFFFFFFFB < 3 sai -> khong re
        i_('addi', 11, 0, 3),
        br('bgeu', 1, 2, 8),          # dung -> re
        i_('addi', 12, 0, 4),         # bi nhay
        br('bge', 2, 2, 8),           # bang nhau -> re
        i_('addi', 13, 0, 5),         # bi nhay
        br('blt', 2, 2, 8),           # bang nhau -> khong re
        i_('addi', 14, 0, 6),
        lui(15, 0x80000),             # 0x80000000: so am nho nhat
        br('blt', 15, 0, 8),          # am < 0 -> re
        i_('addi', 16, 0, 7),         # bi nhay
        br('bltu', 0, 15, 8),         # 0 < 0x80000000 khong dau -> re
        i_('addi', 17, 0, 8),         # bi nhay
        i_('addi', 18, 0, 9),
    ]))

    P.append(("x0  (x0 luon bang 0)", [
        i_('addi', 0, 0, 5),
        r_('add', 1, 0, 0),
        lw(0, 0, 4),
        i_('addi', 2, 0, 1),
        r_('sub', 0, 2, 2),
        r_('add', 3, 0, 2),
        i_('addi', 4, 0, 6),
        r_('add', 0, 4, 4),
        r_('add', 5, 0, 4),           # forwarding khong duoc lay x0 gia
        lw(0, 0, 8),
        r_('add', 6, 0, 2),
        br('beq', 0, 0, 8),
        i_('addi', 7, 0, 7),
        i_('addi', 8, 0, 8),
    ]))

    P.append(("mem_order  (thu tu ghi/doc bo nho)", [
        i_('addi', 1, 0, 0x11),
        i_('addi', 2, 0, 0x22),
        i_('addi', 3, 0, 0x33),
        sw(1, 0, 32),
        sw(2, 0, 32),                 # ghi de cung dia chi
        sw(3, 0, 36),
        lw(4, 0, 32),
        lw(5, 0, 36),
        lw(6, 0, 40),                 # du lieu khoi tao
        sw(4, 0, 40),
        lw(7, 0, 40),
        r_('add', 8, 4, 5),
        sw(8, 0, 44),
        lw(9, 0, 44),
        i_('addi', 10, 0, 48),        # dia chi dong
        sw(9, 10, 0),
        sw(8, 10, 4),
        lw(11, 10, 0),
        lw(12, 10, 4),
        r_('add', 13, 11, 12),
    ]))

    P.append(("shifts  (slli/srli/srai/sll/srl/sra, dich 0 va 31)", [
        i_('addi', 1, 0, -1),
        i_('slli', 2, 1, 31),
        i_('srli', 3, 2, 31),
        i_('srai', 4, 2, 31),
        i_('srai', 5, 2, 4),
        i_('srli', 6, 2, 4),
        i_('slli', 7, 1, 0),
        i_('addi', 8, 0, 31),
        r_('sll', 9, 1, 8),
        r_('srl', 10, 9, 8),
        r_('sra', 11, 9, 8),
        i_('addi', 12, 0, 33),        # chi lay 5 bit thap = 1
        r_('sll', 13, 1, 12),
        r_('srl', 14, 1, 12),
        r_('sra', 15, 2, 12),
        i_('xori', 16, 1, 0x55),
        i_('ori', 17, 2, 0x7F),
        i_('andi', 18, 1, -16),
    ]))
    return P


# =============================================================== chuong trinh ngau nhien
POOL = list(range(1, 11))          # thanh ghi dung nhieu -> nhieu phu thuoc du lieu
SRC = POOL + [0]
DST = POOL + [0]


def rand_alu(rng):
    if rng.random() < 0.5:
        m = rng.choice(list(RF3.keys()))
        return r_(m, rng.choice(DST), rng.choice(SRC), rng.choice(SRC))
    m = rng.choice(['addi', 'slti', 'sltiu', 'xori', 'ori', 'andi', 'slli', 'srli', 'srai'])
    imm = rng.choice([0, 1, -1, 5, -8, 31, 0x7FF, -0x800, rng.randint(-2048, 2047)])
    return i_(m, rng.choice(DST), rng.choice(SRC), imm)


def rand_mem(rng, seq):
    """tra ve danh sach lenh (co the nhieu hon 1: dia chi dong)"""
    off = 4 * rng.randint(0, MEM_WORDS - 1)
    if rng.random() < 0.25:                      # dia chi tinh bang thanh ghi vua ghi (forwarding dia chi)
        seq.append(i_('addi', 30, 0, off))
        base, o = 30, 0
    else:
        base, o = 0, off
    if rng.random() < 0.5:
        seq.append(lw(rng.choice(DST), base, o))
    else:
        seq.append(sw(rng.choice(SRC), base, o))


def rand_filler(rng, seq):
    k = rng.random()
    if k < 0.6:
        seq.append(rand_alu(rng))
    else:
        rand_mem(rng, seq)


def rand_prog(seed, n=44):
    rng = random.Random(seed)
    seq = []
    for r in range(1, 9):                        # gia tri dau ngau nhien (lon / am)
        seq.append(lui(r, rng.randint(0, 0xFFFFF)))
        seq.append(i_('addi', r, r, rng.randint(-2048, 2047)))
    while len(seq) < n:
        k = rng.random()
        if k < 0.40:
            seq.append(rand_alu(rng))
        elif k < 0.58:
            rand_mem(rng, seq)
        elif k < 0.72:                           # nhanh tien, nhay k lenh
            m = rng.choice(list(BF3.keys()))
            sk = rng.randint(1, 3)
            seq.append(br(m, rng.choice(SRC), rng.choice(SRC), 4 * (sk + 1)))
            for _ in range(sk):
                rand_filler(rng, seq)            # co the la store/load: kiem tra sai duong
        elif k < 0.78:                           # JAL tien
            sk = rng.randint(0, 3)
            seq.append(jal(rng.choice(DST), 4 * (sk + 1)))
            for _ in range(sk):
                rand_filler(rng, seq)
        elif k < 0.84:                           # JALR tien
            sk = rng.randint(0, 3)
            i = len(seq)
            off = rng.choice([-8, 0, 4])
            target = 4 * (i + 2 + sk)
            seq.append(i_('addi', 28, 0, target - off))
            seq.append(jalr(rng.choice(DST), 28, off))
            for _ in range(sk):
                rand_filler(rng, seq)
        elif k < 0.90:
            seq.append(lui(rng.choice(DST), rng.randint(0, 0xFFFFF)))
        elif k < 0.96:                           # vong lap nho
            cnt = rng.randint(2, 4)
            body = [rand_alu(rng) for _ in range(rng.randint(1, 3))]
            body = [b for b in body]
            seq.append(i_('addi', 29, 0, cnt))
            seq.extend(body)
            seq.append(i_('addi', 29, 29, -1))
            seq.append(br('bne', 29, 0, -4 * (len(body) + 1)))
        else:
            seq.append(nop())
    return seq


# =============================================================== sinh testbench
def build_case(name, seq):
    seq = list(seq) + [halt()]
    prog = [w for _, w in seq]
    assert len(prog) <= 120, (name, len(prog))
    m = Model(MEM_INIT).run(prog)
    assert len(m.tx) <= 256, (name, len(m.tx))
    return dict(name=name, seq=seq, prog=prog, model=m, halt_pc=m.pc)


def emit(cases, path, module, title):
    L = []
    for t, c in enumerate(cases):
        m = c['model']
        L.append(f"        // ---------- [{t}] {c['name']} ----------")
        L.append(f"        pname[{t}] = \"{c['name'].split('(')[0].strip()}\"; halt_pc_t[{t}] = 32'h{c['halt_pc']:X}; "
                 f"ntx_t[{t}] = {len(m.tx)};")
        for i, (txt, w) in enumerate(c['seq']):
            L.append(f"        P({t},{i:3d},32'h{w:08X});   // 0x{i*4:03X}: {txt}")
        for r in range(1, 32):
            if m.reg[r]:
                L.append(f"        E({t},{r:2d},32'h{m.reg[r]:08X});")
        for k in range(MEM_WORDS):
            v = m.mem.get(k, MEM_INIT[k])
            if v != MEM_INIT[k]:
                L.append(f"        W({t},{k:2d},32'h{v:08X});")
        for i, (isw, a, d) in enumerate(m.tx):
            L.append(f"        X({t},{i:3d},1'b{isw},32'h{a:03X},32'h{d:08X});")
    body = "\n".join(L)
    tmpl = open(__file__.rsplit('/', 1)[0] + '/tb_core_table.template', encoding='utf-8').read()
    out = (tmpl.replace('@@MODULE@@', module).replace('@@TITLE@@', title)
               .replace('@@NT@@', str(len(cases))).replace('@@TABLE@@', body))
    open(path, 'w', encoding='utf-8').write(out)
    nins = sum(len(c['seq']) for c in cases)
    print(f"{path}: {len(cases)} chuong trinh, {nins} lenh, "
          f"{sum(len(c['model'].tx) for c in cases)} giao dich bus", file=sys.stderr)


if __name__ == '__main__':
    outdir = sys.argv[1]
    dcases = [build_case(n, s) for n, s in directed()]
    emit(dcases, f"{outdir}/tb_core_full.sv", "tb_core_full", "CORE FULL TEST")
    NR = int(sys.argv[2]) if len(sys.argv) > 2 else 24
    rcases = [build_case(f"random_seed_{s}", rand_prog(1000 + s)) for s in range(NR)]
    emit(rcases, f"{outdir}/tb_core_random.sv", "tb_core_random", "CORE RANDOM TEST")
