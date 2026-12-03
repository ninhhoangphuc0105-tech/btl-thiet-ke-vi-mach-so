#!/usr/bin/env python3
"""Assembler toi gian cho tap lenh: ADDI, LW, SW, BEQ, BNE (+ nhan).
Dung:  python3 asm.py program.S program.mem
"""
import re, sys

def reg(s):
    m = re.fullmatch(r'x(\d+)', s.strip())
    assert m and 0 <= int(m.group(1)) < 32, f"thanh ghi sai: {s}"
    return int(m.group(1))

def num(s): return int(s.strip(), 0)

def enc_i(op, f3, rd, rs1, imm):
    assert -2048 <= imm < 2048, f"imm ngoai tam: {imm}"
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def enc_s(op, f3, rs1, rs2, imm):
    assert -2048 <= imm < 2048
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | op

def enc_b(op, f3, rs1, rs2, imm):
    assert imm % 2 == 0 and -4096 <= imm < 4096
    imm &= 0x1FFF
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15) | \
           (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | op

def parse(path):
    lines, labels, pc = [], {}, 0
    for raw in open(path, encoding='utf-8'):
        t = raw.split('#')[0].strip()
        if not t: continue
        while True:
            m = re.match(r'(\w+):\s*(.*)', t)
            if not m: break
            labels[m.group(1)] = pc; t = m.group(2)
        if t: lines.append((pc, t)); pc += 4
    return lines, labels

def assemble(path):
    lines, labels = parse(path)
    words = []
    for pc, t in lines:
        op, _, rest = t.partition(' ')
        a = [x.strip() for x in rest.split(',')]
        if op == 'addi':   w = enc_i(0x13, 0, reg(a[0]), reg(a[1]), num(a[2]))
        elif op == 'lw':
            m = re.fullmatch(r'(-?\w+)\((x\d+)\)', a[1]); w = enc_i(0x03, 2, reg(a[0]), reg(m.group(2)), num(m.group(1)))
        elif op == 'sw':
            m = re.fullmatch(r'(-?\w+)\((x\d+)\)', a[1]); w = enc_s(0x23, 2, reg(m.group(2)), reg(a[0]), num(m.group(1)))
        elif op in ('beq', 'bne'):
            off = labels[a[2]] - pc
            w = enc_b(0x63, 0 if op == 'beq' else 1, reg(a[0]), reg(a[1]), off)
        else: raise SystemExit(f"lenh khong ho tro: {t}")
        words.append((pc, w, t))
    return words

if __name__ == '__main__':
    words = assemble(sys.argv[1])
    with open(sys.argv[2], 'w') as f:
        for pc, w, t in words: f.write(f"{w:08x}\n")
    for pc, w, t in words: print(f"{pc:04x}: {w:08x}   {t}")
