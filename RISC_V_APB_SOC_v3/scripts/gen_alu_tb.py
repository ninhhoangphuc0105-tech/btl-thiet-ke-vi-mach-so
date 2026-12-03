#!/usr/bin/env python3
"""Sinh tb/tb_alu_edge.sv cho ALU moi (SrcA, SrcB, ALUControl -> ALUResult, Zero).
Gia tri mong doi do Python tinh, khong tinh tay.   Dung: python3 gen_alu_tb.py <file_ra.sv>"""
import sys
M = 0xFFFFFFFF
def sx(v): return v - (1 << 32) if v >> 31 else v

NAMES = {0: 'ADD', 1: 'SUB(beq)', 2: 'AND', 3: 'OR', 4: 'XOR', 5: 'SLT/BLT', 6: 'SLTU/BLTU', 7: 'SLL',
         8: 'SRL', 9: 'BGE', 10: 'BGEU', 11: 'SRA', 12: 'BNE', 13: '(khong dung)', 14: '(khong dung)', 15: 'PASS B'}

def alu(c, a, b):
    sh = b & 31
    z = 0
    if c == 0:   r = (a + b) & M
    elif c == 1: r = (a - b) & M; z = int(r == 0)
    elif c == 2: r = a & b
    elif c == 3: r = a | b
    elif c == 4: r = a ^ b
    elif c == 5: r = int(sx(a) < sx(b)); z = int(r == 1)
    elif c == 6: r = int(a < b);         z = int(r == 1)
    elif c == 7: r = (a << sh) & M
    elif c == 8: r = a >> sh
    elif c == 9: r = int(sx(a) >= sx(b)); z = int(r == 1)
    elif c == 10: r = int(a >= b);        z = int(r == 1)
    elif c == 11: r = (sx(a) >> sh) & M
    elif c == 12: r = (a - b) & M; z = int(r != 0)
    elif c == 15: r = b
    else: r = 0
    return r, z

vals = [0, 1, M, 0x7FFFFFFF, 0x80000000, 0xFFFFFFF8, 15, 0xAAAAAAAA, 0x55555555, 0xFFFFFFFB, 3]
cases = [(c, a, b) for c in range(16) for a in vals for b in vals]
for c in (7, 8, 11):
    for a in (1, 0x80000000, 0xFFFFFFFF, 0x12345678):
        for b in (0, 1, 31, 32 + 5, 0xFFFFFFE0):
            cases.append((c, a, b))
lines = []
for c, a, b in cases:
    r, z = alu(c, a, b)
    lines.append(f"        t(4'd{c}, 32'h{a:08X}, 32'h{b:08X}, 32'h{r:08X}, 1'b{z});")
legend = "\n".join(f"//   {c:2d} ({c:04b}) {n}" for c, n in NAMES.items())
tb = f"""`timescale 1ns/1ps

// =====================================================================
// TESTBENCH ALU GIA TRI BIEN - tu cham diem (PASS/FAIL)
// Tat ca 16 ma ALUControl x cac gia tri 0, 1, 0xFFFFFFFF, 0x7FFFFFFF, 0x80000000, -8, 15,
// 0xAAAAAAAA, 0x55555555, -5, 3  (kiem tra ca ket qua lan co Zero).
// Gia tri mong doi do Python sinh ra (scripts/gen_alu_tb.py) - FILE TU DONG SINH, dung sua tay.
//
// Ma ALUControl:
{legend}
// =====================================================================
module tb_alu_edge;

    logic [31:0] SrcA, SrcB, ALUResult;
    logic [3:0]  ALUControl;
    logic        Zero;

    integer errors = 0;
    integer total  = 0;

    alu dut (.SrcA(SrcA), .SrcB(SrcB), .ALUControl(ALUControl), .Zero(Zero), .ALUResult(ALUResult));

    task automatic t(input [3:0] c, input [31:0] ia, input [31:0] ib,
                     input [31:0] exp_r, input exp_z);
        begin
            ALUControl = c; SrcA = ia; SrcB = ib;
            #1;
            total++;
            if (ALUResult !== exp_r || Zero !== exp_z) begin
                $display("LOI  op=%0d a=0x%08h b=0x%08h : result=0x%08h zero=%b, mong doi 0x%08h zero=%b",
                         c, ia, ib, ALUResult, Zero, exp_r, exp_z);
                errors++;
            end
        end
    endtask

    initial begin
{chr(10).join(lines)}

        $display("==============================");
        $display("Da kiem tra %0d truong hop", total);
        if (errors == 0) $display("ALU EDGE TEST PASSED");
        else             $display("ALU EDGE TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end

endmodule
"""
open(sys.argv[1], 'w').write(tb)
print(len(cases), "truong hop", file=sys.stderr)
