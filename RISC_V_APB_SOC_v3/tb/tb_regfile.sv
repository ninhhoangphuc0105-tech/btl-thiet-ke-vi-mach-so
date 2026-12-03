`timescale 1ns/1ps

// =====================================================================
// TESTBENCH REGISTER FILE (ghi o SUON XUONG clock, doc to hop) - tu cham diem
//  x0 luon = 0 | ghi chi khi WE3=1 | ghi o negedge (nua sau chu ky) | 2 cong doc doc lap |
//  cong test | ghi de | ghi 31 thanh ghi roi doc lai | gia tri ban dau = 0 (khong X)
// =====================================================================
module tb_regfile;

    logic        clk = 0, WE3 = 0;
    logic [4:0]  A1 = 0, A2 = 0, A3 = 0, testRegAddress = 0;
    logic [31:0] WD3 = 0, RD1, RD2, testRegData;
    integer errors = 0, i;

    register_file dut (.clk(clk), .A1(A1), .A2(A2), .A3(A3), .WD3(WD3), .WE3(WE3),
                       .testRegAddress(testRegAddress), .testRegData(testRegData), .RD1(RD1), .RD2(RD2));

    always #5 clk = ~clk;

    task automatic chk(input string name, input [31:0] got, input [31:0] exp);
        begin
            if (got !== exp) begin
                $display("LOI  %s: 0x%08h, mong doi 0x%08h", name, got, exp);
                errors++;
            end
        end
    endtask

    // ghi 1 thanh ghi: dat tin hieu ngay sau suon len, du lieu vao thanh ghi o suon xuong ke tiep
    task automatic write_reg(input [4:0] a, input [31:0] d);
        begin
            @(posedge clk); #1;
            A3 = a; WD3 = d; WE3 = 1;
            @(negedge clk); #1;           // da ghi xong
            WE3 = 0;
        end
    endtask

    initial begin
        // ---- 0. gia tri ban dau: tat ca = 0, khong X ----
        for (i = 0; i < 32; i = i + 1) begin
            A1 = i; A2 = 31 - i; testRegAddress = i; #1;
            chk($sformatf("ban dau x%0d (RD1)", i), RD1, 32'd0);
            chk($sformatf("ban dau x%0d (RD2)", 31 - i), RD2, 32'd0);
            chk($sformatf("ban dau x%0d (test)", i), testRegData, 32'd0);
        end

        // ---- 1. ghi / doc co ban + thoi diem ghi ----
        @(posedge clk); #1;
        A3 = 5; WD3 = 32'hDEADBEEF; WE3 = 1; A1 = 5; #1;
        chk("truoc suon xuong: chua ghi", RD1, 32'd0);
        @(negedge clk); #1;
        chk("sau suon xuong: da ghi (RD1)", RD1, 32'hDEADBEEF);
        WE3 = 0;

        // ---- 2. WE3 = 0 khong ghi ----
        @(posedge clk); #1;
        A3 = 5; WD3 = 32'h12345678; WE3 = 0;
        @(negedge clk); #1;
        chk("WE3=0 khong ghi", RD1, 32'hDEADBEEF);

        // ---- 3. x0 khong ghi duoc ----
        write_reg(5'd0, 32'hFFFFFFFF);
        A1 = 0; A2 = 0; testRegAddress = 0; #1;
        chk("x0 = 0 (RD1)", RD1, 32'd0);
        chk("x0 = 0 (RD2)", RD2, 32'd0);
        chk("x0 = 0 (test)", testRegData, 32'd0);

        // ---- 4. hai cong doc doc lap + cong test ----
        write_reg(5'd7, 32'h0000_0007);
        write_reg(5'd9, 32'h0000_0009);
        A1 = 7; A2 = 9; testRegAddress = 5; #1;
        chk("RD1 = x7", RD1, 32'h7);
        chk("RD2 = x9", RD2, 32'h9);
        chk("test = x5", testRegData, 32'hDEADBEEF);
        A1 = 9; A2 = 7; #1;
        chk("RD1 = x9", RD1, 32'h9);
        chk("RD2 = x7", RD2, 32'h7);
        A1 = 7; A2 = 7; #1;
        chk("hai cong cung x7 (RD1)", RD1, 32'h7);
        chk("hai cong cung x7 (RD2)", RD2, 32'h7);

        // ---- 5. ghi de ----
        write_reg(5'd7, 32'hA5A5_A5A5);
        A1 = 7; #1;
        chk("ghi de x7", RD1, 32'hA5A5_A5A5);

        // ---- 6. ghi het 31 thanh ghi roi doc lai (khong ghi nham thanh ghi khac) ----
        for (i = 1; i < 32; i = i + 1) write_reg(i[4:0], 32'h1000_0000 + i * 32'h0101_0101);
        for (i = 1; i < 32; i = i + 1) begin
            A1 = i; A2 = 32 - i; testRegAddress = i; #1;
            chk($sformatf("x%0d (RD1)", i), RD1, 32'h1000_0000 + i * 32'h0101_0101);
            if (i != 32 - i) chk($sformatf("x%0d (RD2)", 32 - i), RD2, 32'h1000_0000 + (32 - i) * 32'h0101_0101);
            chk($sformatf("x%0d (test)", i), testRegData, 32'h1000_0000 + i * 32'h0101_0101);
        end
        A1 = 0; #1;
        chk("x0 van = 0 sau khi ghi het", RD1, 32'd0);

        $display("==============================");
        if (errors == 0) $display("REGFILE TEST PASSED");
        else             $display("REGFILE TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end
endmodule
