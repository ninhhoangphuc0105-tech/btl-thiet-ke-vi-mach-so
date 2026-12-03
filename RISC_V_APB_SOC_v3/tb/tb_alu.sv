`timescale 1ns/1ps

// =====================================================================
// TESTBENCH ALU (dinh huong, tu cham diem)
// Kiem tra tung phep + co Zero (dung cho nhanh) + so sanh CO DAU / KHONG DAU.
// Ma ALUControl khop voi control_unit:
//   0000 ADD   0001 SUB(beq)   0010 AND   0011 OR    0100 XOR
//   0101 SLT/BLT(co dau)       0110 SLTU/BLTU        0111 SLL   1000 SRL
//   1001 BGE(co dau)           1010 BGEU             1011 SRA   1100 BNE
//   1111 chuyen SrcB (LUI)
// =====================================================================
module tb_alu;

    logic [31:0] SrcA, SrcB, ALUResult;
    logic [3:0]  ALUControl;
    logic        Zero;
    integer      errors = 0;

    alu dut (.SrcA(SrcA), .SrcB(SrcB), .ALUControl(ALUControl), .Zero(Zero), .ALUResult(ALUResult));

    task automatic t(input string name, input [3:0] c, input [31:0] a, input [31:0] b,
                     input [31:0] exp_r, input exp_z);
        begin
            ALUControl = c; SrcA = a; SrcB = b;
            #1;
            if (ALUResult !== exp_r || Zero !== exp_z) begin
                $display("LOI  %-10s a=0x%08h b=0x%08h : result=0x%08h zero=%b, mong doi 0x%08h zero=%b",
                         name, a, b, ALUResult, Zero, exp_r, exp_z);
                errors++;
            end else
                $display("OK   %-10s a=0x%08h b=0x%08h -> 0x%08h zero=%b", name, a, b, ALUResult, Zero);
        end
    endtask

    initial begin
        t("ADD",        4'b0000, 32'd10,        32'd20,        32'd30,        1'b0);
        t("ADD wrap",   4'b0000, 32'hFFFFFFFF,  32'd1,         32'd0,         1'b0);
        t("SUB",        4'b0001, 32'd20,        32'd10,        32'd10,        1'b0);
        t("SUB eq",     4'b0001, 32'd7,         32'd7,         32'd0,         1'b1);  // beq: Zero=1
        t("AND",        4'b0010, 32'hFF00,      32'h0F0F,      32'h0F00,      1'b0);
        t("OR",         4'b0011, 32'hFF00,      32'h0F0F,      32'hFF0F,      1'b0);
        t("XOR",        4'b0100, 32'hFF00,      32'h0F0F,      32'hF00F,      1'b0);
        t("SLL",        4'b0111, 32'h0000_0001, 32'd31,        32'h8000_0000, 1'b0);
        t("SRL",        4'b1000, 32'h8000_0000, 32'd31,        32'd1,         1'b0);
        t("SRA",        4'b1011, 32'h8000_0000, 32'd31,        32'hFFFF_FFFF, 1'b0);
        t("SRA +",      4'b1011, 32'h4000_0000, 32'd30,        32'd1,         1'b0);
        // --- so sanh co dau / khong dau: -5 va 3 ---
        t("SLT -5<3",   4'b0101, 32'hFFFF_FFFB, 32'd3,         32'd1,         1'b1);  // co dau: dung
        t("SLT 3<-5",   4'b0101, 32'd3,         32'hFFFF_FFFB, 32'd0,         1'b0);
        t("SLTU -5<3",  4'b0110, 32'hFFFF_FFFB, 32'd3,         32'd0,         1'b0);  // khong dau: sai
        t("SLTU 3<-5",  4'b0110, 32'd3,         32'hFFFF_FFFB, 32'd1,         1'b1);
        t("BGE -5>=3",  4'b1001, 32'hFFFF_FFFB, 32'd3,         32'd0,         1'b0);
        t("BGE 3>=-5",  4'b1001, 32'd3,         32'hFFFF_FFFB, 32'd1,         1'b1);
        t("BGE eq",     4'b1001, 32'd9,         32'd9,         32'd1,         1'b1);
        t("BGEU -5>=3", 4'b1010, 32'hFFFF_FFFB, 32'd3,         32'd1,         1'b1);
        t("BGEU 3>=-5", 4'b1010, 32'd3,         32'hFFFF_FFFB, 32'd0,         1'b0);
        t("MIN<0",      4'b0101, 32'h8000_0000, 32'd0,         32'd1,         1'b1);  // so am nho nhat < 0
        // --- BNE: Zero = 1 khi KHAC nhau ---
        t("BNE ne",     4'b1100, 32'd5,         32'd6,         32'hFFFF_FFFF, 1'b1);
        t("BNE eq",     4'b1100, 32'd6,         32'd6,         32'd0,         1'b0);
        // --- LUI va ma khong dung ---
        t("PASS B",     4'b1111, 32'hDEAD,      32'h1234_5000, 32'h1234_5000, 1'b0);
        t("ma 1101",    4'b1101, 32'd1,         32'd1,         32'd0,         1'b0);
        t("ma 1110",    4'b1110, 32'd1,         32'd1,         32'd0,         1'b0);
        // --- Zero khong duoc "nho" gia tri cu voi lenh khong phai nhanh ---
        t("SUB eq",     4'b0001, 32'd3,         32'd3,         32'd0,         1'b1);
        t("ADD zero?",  4'b0000, 32'd1,         32'd2,         32'd3,         1'b0);  // Zero phai ve 0

        $display("==============================");
        if (errors == 0) $display("ALU TEST PASSED");
        else             $display("ALU TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end
endmodule
