`timescale 1ns/1ps

// =====================================================================
// TESTBENCH CONTROL UNIT (tu cham diem)
// Kiem tra tin hieu dieu khien cua TUNG loai lenh:
//   R-type, I-type (ALU), LW/LB/LH/LBU/LHU, SW, nhanh (6 loai), JAL, JALR, LUI, va opcode la / bubble.
// + Kiem tra HOI QUY loi latch: sau khi giai ma LW, cac lenh branch/store/JAL/R-type KHONG duoc
//   "thua huong" ResultSrcD = 01 (neu thua huong, MEM se sinh giao dich APB doc thua).
// =====================================================================
module tb_control_unit;

    logic [6:0] op;
    logic [2:0] funct3;
    logic       funct7;
    logic       RegWriteD, MemWriteD, JumpD, BranchD, ALUSrcD, JALRInstrD;
    logic [1:0] ResultSrcD;
    logic [3:0] ALUControlD;
    logic [2:0] ImmSrcD, AddressingControlD;

    integer errors = 0;
    integer total  = 0;

    control_unit dut (
        .op(op), .funct3(funct3), .funct7(funct7),
        .RegWriteD(RegWriteD), .ResultSrcD(ResultSrcD), .MemWriteD(MemWriteD),
        .JumpD(JumpD), .BranchD(BranchD), .ALUControlD(ALUControlD), .ALUSrcD(ALUSrcD),
        .ImmSrcD(ImmSrcD), .JALRInstrD(JALRInstrD), .AddressingControlD(AddressingControlD)
    );

    // use_imm = 1: kiem tra ImmSrcD;  use_ac = 1: kiem tra AddressingControlD (= funct3)
    task automatic chk(input string name, input [6:0] o, input [2:0] f3, input f7,
                       input rw, input [1:0] rs, input mw, input j, input b,
                       input [3:0] alu, input asrc, input use_imm, input [2:0] imm,
                       input jalr, input use_ac);
        logic ok;
        begin
            op = o; funct3 = f3; funct7 = f7;
            #1;
            total++;
            ok = (RegWriteD === rw) && (ResultSrcD === rs) && (MemWriteD === mw) && (JumpD === j) &&
                 (BranchD === b) && (ALUControlD === alu) && (ALUSrcD === asrc) && (JALRInstrD === jalr);
            if (use_imm) ok = ok && (ImmSrcD === imm);
            if (use_ac)  ok = ok && (AddressingControlD === f3);
            if (!ok) begin
                errors++;
                $display("LOI  %-8s op=%b f3=%b f7=%b : rw=%b rs=%b mw=%b j=%b b=%b alu=%b asrc=%b imm=%b jalr=%b ac=%b",
                         name, o, f3, f7, RegWriteD, ResultSrcD, MemWriteD, JumpD, BranchD, ALUControlD, ALUSrcD, ImmSrcD, JALRInstrD, AddressingControlD);
                $display("     mong doi          : rw=%b rs=%b mw=%b j=%b b=%b alu=%b asrc=%b imm=%b jalr=%b",
                         rw, rs, mw, j, b, alu, asrc, imm, jalr);
            end
        end
    endtask

    localparam [6:0] OP_R = 7'b0110011, OP_I = 7'b0010011, OP_LW = 7'b0000011, OP_SW = 7'b0100011,
                     OP_B = 7'b1100011, OP_JAL = 7'b1101111, OP_JALR = 7'b1100111, OP_LUI = 7'b0110111;

    initial begin
        // ---------------- R-type: RegWrite=1, ResultSrc=00, ALUSrc=0 ----------------
        //          ten      op    f3     f7  rw rs   mw j  b  alu     asrc use_imm imm  jalr use_ac
        chk("ADD",  OP_R, 3'b000, 1'b0, 1,2'b00,0,0,0,4'b0000,0, 0,3'b000, 0,0);
        chk("SUB",  OP_R, 3'b000, 1'b1, 1,2'b00,0,0,0,4'b0001,0, 0,3'b000, 0,0);
        chk("SLL",  OP_R, 3'b001, 1'b0, 1,2'b00,0,0,0,4'b0111,0, 0,3'b000, 0,0);
        chk("SLT",  OP_R, 3'b010, 1'b0, 1,2'b00,0,0,0,4'b0101,0, 0,3'b000, 0,0);
        chk("SLTU", OP_R, 3'b011, 1'b0, 1,2'b00,0,0,0,4'b0110,0, 0,3'b000, 0,0);
        chk("XOR",  OP_R, 3'b100, 1'b0, 1,2'b00,0,0,0,4'b0100,0, 0,3'b000, 0,0);
        chk("SRL",  OP_R, 3'b101, 1'b0, 1,2'b00,0,0,0,4'b1000,0, 0,3'b000, 0,0);
        chk("SRA",  OP_R, 3'b101, 1'b1, 1,2'b00,0,0,0,4'b1011,0, 0,3'b000, 0,0);
        chk("OR",   OP_R, 3'b110, 1'b0, 1,2'b00,0,0,0,4'b0011,0, 0,3'b000, 0,0);
        chk("AND",  OP_R, 3'b111, 1'b0, 1,2'b00,0,0,0,4'b0010,0, 0,3'b000, 0,0);

        // ---------------- I-type ALU: ALUSrc=1, ImmSrc=000 ----------------
        chk("ADDI", OP_I, 3'b000, 1'b0, 1,2'b00,0,0,0,4'b0000,1, 1,3'b000, 0,0);
        chk("SLTI", OP_I, 3'b010, 1'b0, 1,2'b00,0,0,0,4'b0101,1, 1,3'b000, 0,0);
        chk("SLTIU",OP_I, 3'b011, 1'b0, 1,2'b00,0,0,0,4'b0110,1, 1,3'b000, 0,0);
        chk("XORI", OP_I, 3'b100, 1'b0, 1,2'b00,0,0,0,4'b0100,1, 1,3'b000, 0,0);
        chk("ORI",  OP_I, 3'b110, 1'b0, 1,2'b00,0,0,0,4'b0011,1, 1,3'b000, 0,0);
        chk("ANDI", OP_I, 3'b111, 1'b0, 1,2'b00,0,0,0,4'b0010,1, 1,3'b000, 0,0);
        chk("SLLI", OP_I, 3'b001, 1'b0, 1,2'b00,0,0,0,4'b0111,1, 1,3'b000, 0,0);
        chk("SRLI", OP_I, 3'b101, 1'b0, 1,2'b00,0,0,0,4'b1000,1, 1,3'b000, 0,0);
        chk("SRAI", OP_I, 3'b101, 1'b1, 1,2'b00,0,0,0,4'b1011,1, 1,3'b000, 0,0);

        // ---------------- Load: ResultSrc=01, ALU cong dia chi, AddressingControl = funct3 ----------------
        chk("LB",   OP_LW, 3'b000, 1'b0, 1,2'b01,0,0,0,4'b0000,1, 1,3'b000, 0,1);
        chk("LH",   OP_LW, 3'b001, 1'b0, 1,2'b01,0,0,0,4'b0000,1, 1,3'b000, 0,1);
        chk("LW",   OP_LW, 3'b010, 1'b0, 1,2'b01,0,0,0,4'b0000,1, 1,3'b000, 0,1);
        chk("LBU",  OP_LW, 3'b100, 1'b0, 1,2'b01,0,0,0,4'b0000,1, 1,3'b000, 0,1);
        chk("LHU",  OP_LW, 3'b101, 1'b0, 1,2'b01,0,0,0,4'b0000,1, 1,3'b000, 0,1);

        // ---------------- Store: MemWrite=1, RegWrite=0, ImmSrc=001 ----------------
        chk("SW",   OP_SW, 3'b010, 1'b0, 0,2'b00,1,0,0,4'b0000,1, 1,3'b001, 0,1);

        // ---------------- Nhanh: Branch=1, ALUSrc=0, ImmSrc=010 ----------------
        chk("BEQ",  OP_B, 3'b000, 1'b0, 0,2'b00,0,0,1,4'b0001,0, 1,3'b010, 0,0);
        chk("BNE",  OP_B, 3'b001, 1'b0, 0,2'b00,0,0,1,4'b1100,0, 1,3'b010, 0,0);
        chk("BLT",  OP_B, 3'b100, 1'b0, 0,2'b00,0,0,1,4'b0101,0, 1,3'b010, 0,0);
        chk("BGE",  OP_B, 3'b101, 1'b0, 0,2'b00,0,0,1,4'b1001,0, 1,3'b010, 0,0);
        chk("BLTU", OP_B, 3'b110, 1'b0, 0,2'b00,0,0,1,4'b0110,0, 1,3'b010, 0,0);
        chk("BGEU", OP_B, 3'b111, 1'b0, 0,2'b00,0,0,1,4'b1010,0, 1,3'b010, 0,0);

        // ---------------- JAL / JALR / LUI ----------------
        // (JAL: ALUControl/ALUSrc khong dung -> khong kiem tra qua chk, kiem tra rieng ben duoi)
        op = OP_JAL; funct3 = 0; funct7 = 0; #1; total++;
        if (!(RegWriteD === 1 && ResultSrcD === 2'b10 && MemWriteD === 0 && JumpD === 1 && BranchD === 0 &&
              ImmSrcD === 3'b011 && JALRInstrD === 0)) begin
            errors++; $display("LOI  JAL: rw=%b rs=%b mw=%b j=%b b=%b imm=%b jalr=%b", RegWriteD, ResultSrcD, MemWriteD, JumpD, BranchD, ImmSrcD, JALRInstrD);
        end
        chk("JALR", OP_JALR, 3'b000, 1'b0, 1,2'b10,0,1,0,4'b0000,1, 1,3'b000, 1,0);
        chk("LUI",  OP_LUI,  3'b000, 1'b0, 1,2'b00,0,0,0,4'b1111,1, 1,3'b100, 0,0);

        // ---------------- bubble (lenh 0), AUIPC (chua ho tro), opcode la: khong duoc co tac dung phu ----------------
        chk("bubble", 7'b0000000, 3'b000, 1'b0, 0,2'b00,0,0,0,4'b0000,0, 0,3'b000, 0,0);
        chk("AUIPC",  7'b0010111, 3'b000, 1'b0, 0,2'b00,0,0,0,4'b0000,0, 0,3'b000, 0,0);
        chk("la 7F",  7'b1111111, 3'b111, 1'b1, 0,2'b00,0,0,0,4'b0000,0, 0,3'b000, 0,0);

        // ---------------- HOI QUY LATCH: sau LW, cac lenh khac khong duoc giu ResultSrcD = 01 ----------------
        // Lap lai: LW -> lenh khac -> kiem tra ResultSrc / MemWrite / Jump / Branch / RegWrite
        op = OP_LW; funct3 = 3'b010; funct7 = 0; #1;
        chk("BEQ/LW", OP_B,   3'b000, 1'b0, 0,2'b00,0,0,1,4'b0001,0, 1,3'b010, 0,0);
        op = OP_LW; funct3 = 3'b010; funct7 = 0; #1;
        chk("BNE/LW", OP_B,   3'b001, 1'b0, 0,2'b00,0,0,1,4'b1100,0, 1,3'b010, 0,0);
        op = OP_LW; funct3 = 3'b010; funct7 = 0; #1;
        chk("SW/LW",  OP_SW,  3'b010, 1'b0, 0,2'b00,1,0,0,4'b0000,1, 1,3'b001, 0,1);
        op = OP_JAL; #1;       // ResultSrc 10, roi sang nhanh: ResultSrc phai ve 00
        chk("BEQ/JAL",OP_B,   3'b000, 1'b0, 0,2'b00,0,0,1,4'b0001,0, 1,3'b010, 0,0);
        op = OP_LW; funct3 = 3'b010; #1;
        chk("ADD/LW", OP_R,   3'b000, 1'b0, 1,2'b00,0,0,0,4'b0000,0, 0,3'b000, 0,0);
        op = OP_JALR; #1;      // JALR roi sang lenh bubble: Jump/JALR phai ve 0
        chk("nop/JALR", 7'b0000000, 3'b000, 1'b0, 0,2'b00,0,0,0,4'b0000,0, 0,3'b000, 0,0);

        $display("==============================");
        $display("Da kiem tra %0d lenh/tinh huong", total);
        if (errors == 0) $display("CONTROL UNIT TEST PASSED");
        else             $display("CONTROL UNIT TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end
endmodule
