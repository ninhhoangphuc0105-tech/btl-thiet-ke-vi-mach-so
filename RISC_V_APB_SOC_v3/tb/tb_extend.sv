`timescale 1ns/1ps

// =====================================================================
// TESTBENCH EXTEND (bo sinh immediate) - tu cham diem
// Dung truong bit cua lenh tu cac gia tri imm da biet, so voi gia tri dung (tinh trong testbench):
//   I (000)  S (001)  B (010)  J (011)  U (100)    + ma khong dung (101..111) -> 0
// Kiem tra gia tri duong, am, bien (+-2048, +-4096, +-1MB, bit cao nhat), va ~1000 gia tri ngau nhien.
// =====================================================================
module tb_extend;

    logic [31:7] Immediate;
    logic [2:0]  ImmSrcD;
    logic [31:0] ExtImmD;
    integer errors = 0, total = 0;

    extend dut (.Immediate(Immediate), .ImmSrcD(ImmSrcD), .ExtImmD(ExtImmD));

    task automatic chk(input string name, input [2:0] src, input [31:0] fields_bits_31_7_as_25bits,
                       input [31:0] expected, input [31:0] imm_for_print);
        begin
            ImmSrcD = src; Immediate = fields_bits_31_7_as_25bits[24:0];
            #1; total++;
            if (ExtImmD !== expected) begin
                errors++;
                $display("LOI  %s imm=%0d (0x%08h): ExtImm=0x%08h, mong doi 0x%08h", name, $signed(imm_for_print), imm_for_print, ExtImmD, expected);
            end
        end
    endtask

    // ---- dung truong bit instr[31:7] cho tung dinh dang (rs1/rs2/rd/f3 tuy y: dung gia tri co dinh) ----
    function automatic [24:0] enc_i(input [11:0] imm);
        enc_i = {imm[11:0], 5'd3, 3'd0, 5'd5};
    endfunction
    function automatic [24:0] enc_s(input [11:0] imm);
        enc_s = {imm[11:5], 5'd6, 5'd7, 3'd2, imm[4:0]};
    endfunction
    function automatic [24:0] enc_b(input [12:0] imm);          // imm[0] = 0
        enc_b = {imm[12], imm[10:5], 5'd6, 5'd7, 3'd0, imm[4:1], imm[11]};
    endfunction
    function automatic [24:0] enc_j(input [20:0] imm);          // imm[0] = 0
        enc_j = {imm[20], imm[10:1], imm[11], imm[19:12], 5'd1};
    endfunction
    function automatic [24:0] enc_u(input [19:0] imm20);
        enc_u = {imm20, 5'd9};
    endfunction

    integer k;
    logic [31:0] r;
    logic [11:0] i12;
    logic [12:0] b13;
    logic [20:0] j21;
    logic [19:0] u20;

    task automatic all_formats(input [31:0] seed);
        begin
            i12 = seed[11:0];
            b13 = {seed[11:0], 1'b0};
            j21 = {seed[19:0], 1'b0};
            u20 = seed[19:0];
            chk("I", 3'b000, {7'd0, enc_i(i12)}, {{20{i12[11]}}, i12},            {{20{i12[11]}}, i12});
            chk("S", 3'b001, {7'd0, enc_s(i12)}, {{20{i12[11]}}, i12},            {{20{i12[11]}}, i12});
            chk("B", 3'b010, {7'd0, enc_b(b13)}, {{19{b13[12]}}, b13},            {{19{b13[12]}}, b13});
            chk("J", 3'b011, {7'd0, enc_j(j21)}, {{11{j21[20]}}, j21},            {{11{j21[20]}}, j21});
            chk("U", 3'b100, {7'd0, enc_u(u20)}, {u20, 12'd0},                    {u20, 12'd0});
        end
    endtask

    initial begin
        // bien / dac biet
        all_formats(32'h0000_0000);
        all_formats(32'h0000_0001);
        all_formats(32'h0000_07FF);     // +2047
        all_formats(32'h0000_0800);     // -2048
        all_formats(32'h0000_0FFF);     // -1
        all_formats(32'h0007_FFFF);
        all_formats(32'h0008_0000);
        all_formats(32'h000F_FFFF);
        all_formats(32'h0005_5555);
        all_formats(32'h000A_AAAA);
        // ngau nhien
        for (k = 0; k < 1000; k = k + 1) begin
            r = $urandom;
            all_formats(r);
        end
        // ma ImmSrcD khong dung -> 0
        for (k = 5; k < 8; k = k + 1) begin
            ImmSrcD = k[2:0]; Immediate = 25'h1FF_FFFF; #1; total++;
            if (ExtImmD !== 32'd0) begin errors++; $display("LOI  ImmSrc=%0d khong dung phai ra 0, nhan 0x%08h", k, ExtImmD); end
        end

        $display("==============================");
        $display("Da kiem tra %0d truong hop", total);
        if (errors == 0) $display("EXTEND TEST PASSED");
        else             $display("EXTEND TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end
endmodule
