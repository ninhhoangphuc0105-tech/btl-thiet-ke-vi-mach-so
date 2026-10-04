#!/usr/bin/env python3
"""Assembler nho cho cac lenh ma core goc ho tro (RV32I tap con).
Dung:  python3 asm.py prog.S  ->  prog.mem  (moi dong 4 byte, byte cao truoc, giong instr.mem goc)"""
import sys, re

REG = {f"x{i}": i for i in range(32)}
def reg(s):
    s = s.strip()
    if s not in REG: raise ValueError(f"thanh ghi sai: {s}")
    return REG[s]

R = {  # name: (funct7, funct3)
 'add':(0,0),'sub':(0x20,0),'sll':(0,1),'slt':(0,2),'sltu':(0,3),
 'xor':(0,4),'srl':(0,5),'sra':(0x20,5),'or':(0,6),'and':(0,7)}
I = {'addi':0,'xori':4,'ori':6,'andi':7}                 # funct3
SH = {'slli':(0,1),'srli':(0,5),'srai':(0x20,5)}
LD = {'lb':0,'lh':1,'lw':2,'lbu':4,'lhu':5}
ST = {'sb':0,'sh':1,'sw':2}
BR = {'beq':0,'bne':1}

def enc_r(f7,rs2,rs1,f3,rd,op): return (f7<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(rd<<7)|op
def enc_i(imm,rs1,f3,rd,op):    return ((imm&0xfff)<<20)|(rs1<<15)|(f3<<12)|(rd<<7)|op
def enc_s(imm,rs2,rs1,f3,op):
    imm&=0xfff; return ((imm>>5)<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|((imm&0x1f)<<7)|op
def enc_b(imm,rs2,rs1,f3,op):
    imm&=0x1fff
    return (((imm>>12)&1)<<31)|(((imm>>5)&0x3f)<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(((imm>>1)&0xf)<<8)|(((imm>>11)&1)<<7)|op
def enc_u(imm,rd,op):           return ((imm&0xfffff)<<12)|(rd<<7)|op
def enc_j(imm,rd,op):
    imm&=0x1fffff
    return (((imm>>20)&1)<<31)|(((imm>>1)&0x3ff)<<21)|(((imm>>11)&1)<<20)|(((imm>>12)&0xff)<<12)|(rd<<7)|op

def num(s): return int(s.strip(),0)

def assemble(lines):
    # pass 1: nhan
    labels, items, pc = {}, [], 0
    for ln in lines:
        ln = ln.split('#')[0].strip()
        if not ln: continue
        while ':' in ln:
            lab, ln = ln.split(':',1); labels[lab.strip()] = pc; ln = ln.strip()
        if ln: items.append((pc, ln)); pc += 4
    # pass 2: ma hoa
    words = []
    for pc, ln in items:
        m = ln.split(None,1); op = m[0].lower(); args = [a.strip() for a in m[1].split(',')] if len(m)>1 else []
        def target(t): return (labels[t]-pc) if t in labels else num(t)
        if op in R:
            f7,f3 = R[op]; w = enc_r(f7,reg(args[2]),reg(args[1]),f3,reg(args[0]),0x33)
        elif op in I:
            w = enc_i(num(args[2]),reg(args[1]),I[op],reg(args[0]),0x13)
        elif op in SH:
            f7,f3 = SH[op]; w = enc_i((f7<<5)|(num(args[2])&0x1f),reg(args[1]),f3,reg(args[0]),0x13)
        elif op in LD:
            mm = re.match(r'(-?\w+)\((x\d+)\)', args[1]); w = enc_i(num(mm.group(1)),reg(mm.group(2)),LD[op],reg(args[0]),0x03)
        elif op in ST:
            mm = re.match(r'(-?\w+)\((x\d+)\)', args[1]); w = enc_s(num(mm.group(1)),reg(args[0]),reg(mm.group(2)),ST[op],0x23)
        elif op in BR:
            w = enc_b(target(args[2]),reg(args[1]),reg(args[0]),BR[op],0x63)
        elif op == 'lui':  w = enc_u(num(args[1]),reg(args[0]),0x37)
        elif op == 'jal':  w = enc_j(target(args[1]),reg(args[0]),0x6f)
        elif op == 'jalr': mm = re.match(r'(-?\w+)\((x\d+)\)', args[1]); w = enc_i(num(mm.group(1)),reg(mm.group(2)),0,reg(args[0]),0x67)
        elif op == 'nop':  w = 0x13
        else: raise ValueError(f"lenh khong ho tro: {ln}")
        words.append(w)
    return words

if __name__ == '__main__':
    src = sys.argv[1]; out = src.rsplit('.',1)[0] + '.mem'
    words = assemble(open(src).read().splitlines())
    with open(out,'w') as f:
        for w in words:
            f.write(' '.join(f"{(w>>s)&0xff:02x}" for s in (24,16,8,0)) + '\n')
    print(f"{src}: {len(words)} lenh -> {out}")
