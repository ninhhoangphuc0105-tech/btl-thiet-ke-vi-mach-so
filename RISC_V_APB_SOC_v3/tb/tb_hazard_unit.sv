`timescale 1ns/1ps

// =====================================================================
// TESTBENCH HAZARD UNIT (tu cham diem)
//  - Forwarding: uu tien tang MEM hon tang WB, bo qua x0, can RegWrite
//  - Load-use : dung IF+ID, chen bubble vao EX
//  - Nhay/re  : flush ID va EX
//  - apb_busy : dong bang CA 5 TANG (cho APB hoan tat)
//  Phan 1: cac truong hop dinh huong.  Phan 2: 20000 to hop ngau nhien so voi mo hinh trong TB.
// =====================================================================
module tb_hazard_unit;

    logic [4:0] Rs1E, Rs2E, Rs1D, Rs2D, RdM, RdW, RdE;
    logic       RegWriteM, RegWriteW, PCSrcE, apb_busy;
    logic [1:0] ResultSrcE;
    logic [1:0] ForwardAE, ForwardBE;
    logic       StallFetch, StallDecode, StallExecute, StallMemory, StallWriteback;
    logic       FlushDecode, FlushExecute, FlushWriteback;
    integer errors = 0, total = 0;

    hazard_unit dut (
        .Rs1E(Rs1E), .Rs2E(Rs2E), .Rs1D(Rs1D), .Rs2D(Rs2D), .RdM(RdM), .RdW(RdW), .RdE(RdE),
        .RegWriteM(RegWriteM), .RegWriteW(RegWriteW), .ResultSrcE(ResultSrcE), .PCSrcE(PCSrcE),
        .apb_busy(apb_busy),
        .ForwardAE(ForwardAE), .ForwardBE(ForwardBE),
        .StallFetch(StallFetch), .StallDecode(StallDecode), .StallExecute(StallExecute),
        .StallMemory(StallMemory), .StallWriteback(StallWriteback),
        .FlushDecode(FlushDecode), .FlushExecute(FlushExecute), .FlushWriteback(FlushWriteback)
    );

    task automatic idle();
        begin
            Rs1E = 5'd1; Rs2E = 5'd2; Rs1D = 5'd3; Rs2D = 5'd4;
            RdM = 5'd10; RdW = 5'd11; RdE = 5'd12;
            RegWriteM = 0; RegWriteW = 0; ResultSrcE = 2'b00; PCSrcE = 0; apb_busy = 0;
        end
    endtask

    // so sanh voi gia tri mong doi
    task automatic expect_all(input string name,
                              input [1:0] fa, input [1:0] fb,
                              input sf, input sd, input se, input sm, input sw,
                              input fd, input fe, input fw);
        begin
            #1; total++;
            if ({ForwardAE, ForwardBE, StallFetch, StallDecode, StallExecute, StallMemory, StallWriteback,
                 FlushDecode, FlushExecute, FlushWriteback} !==
                {fa, fb, sf, sd, se, sm, sw, fd, fe, fw}) begin
                errors++;
                $display("LOI  %s:", name);
                $display("     co        : FA=%b FB=%b stall F/D/E/M/W=%b%b%b%b%b flush D/E/W=%b%b%b",
                         ForwardAE, ForwardBE, StallFetch, StallDecode, StallExecute, StallMemory, StallWriteback,
                         FlushDecode, FlushExecute, FlushWriteback);
                $display("     mong doi  : FA=%b FB=%b stall F/D/E/M/W=%b%b%b%b%b flush D/E/W=%b%b%b",
                         fa, fb, sf, sd, se, sm, sw, fd, fe, fw);
            end
        end
    endtask

    // ---------------- mo hinh tham chieu (viet khac RTL: tinh theo tung dieu kien) ----------------
    function automatic [1:0] ref_fwd(input [4:0] rs, input [4:0] rdm, input rwm, input [4:0] rdw, input rww);
        if (rs != 0 && rwm && rs == rdm)      ref_fwd = 2'b10;
        else if (rs != 0 && rww && rs == rdw) ref_fwd = 2'b01;
        else                                  ref_fwd = 2'b00;
    endfunction

    integer k;
    logic        lu, busy;
    logic [31:0] rnd;
    initial begin
        // ---------- 1. DINH HUONG ----------
        idle();                                                     expect_all("khong hazard",        2'b00,2'b00, 0,0,0,0,0, 0,0,0);

        idle(); RdM = 5'd1; RegWriteM = 1;                          expect_all("fwd A tu MEM",        2'b10,2'b00, 0,0,0,0,0, 0,0,0);
        idle(); RdM = 5'd2; RegWriteM = 1;                          expect_all("fwd B tu MEM",        2'b00,2'b10, 0,0,0,0,0, 0,0,0);
        idle(); RdW = 5'd1; RegWriteW = 1;                          expect_all("fwd A tu WB",         2'b01,2'b00, 0,0,0,0,0, 0,0,0);
        idle(); RdW = 5'd2; RegWriteW = 1;                          expect_all("fwd B tu WB",         2'b00,2'b01, 0,0,0,0,0, 0,0,0);
        idle(); RdM = 5'd1; RdW = 5'd1; RegWriteM = 1; RegWriteW = 1;
                                                                    expect_all("MEM uu tien hon WB",  2'b10,2'b00, 0,0,0,0,0, 0,0,0);
        idle(); RdM = 5'd1; RdW = 5'd2; RegWriteM = 1; RegWriteW = 1;
                                                                    expect_all("A tu MEM, B tu WB",   2'b10,2'b01, 0,0,0,0,0, 0,0,0);
        idle(); RdM = 5'd1; RegWriteM = 0;                          expect_all("RegWriteM=0: khong",  2'b00,2'b00, 0,0,0,0,0, 0,0,0);
        idle(); Rs1E = 5'd0; Rs2E = 5'd0; RdM = 5'd0; RdW = 5'd0; RegWriteM = 1; RegWriteW = 1;
                                                                    expect_all("x0 khong forward",    2'b00,2'b00, 0,0,0,0,0, 0,0,0);

        idle(); ResultSrcE = 2'b01; RdE = 5'd3;                     expect_all("load-use qua Rs1D",   2'b00,2'b00, 1,1,0,0,0, 0,1,0);
        idle(); ResultSrcE = 2'b01; RdE = 5'd4;                     expect_all("load-use qua Rs2D",   2'b00,2'b00, 1,1,0,0,0, 0,1,0);
        idle(); ResultSrcE = 2'b01; RdE = 5'd9;                     expect_all("load khong lien quan",2'b00,2'b00, 0,0,0,0,0, 0,0,0);
        idle(); ResultSrcE = 2'b01; RdE = 5'd0; Rs1D = 5'd0; Rs2D = 5'd0;
                                                                    expect_all("load vao x0: khong",  2'b00,2'b00, 0,0,0,0,0, 0,0,0);
        idle(); ResultSrcE = 2'b00; RdE = 5'd3;                     expect_all("khong phai load",     2'b00,2'b00, 0,0,0,0,0, 0,0,0);
        idle(); ResultSrcE = 2'b10; RdE = 5'd3;                     expect_all("JAL/JALR khong stall",2'b00,2'b00, 0,0,0,0,0, 0,0,0);

        idle(); PCSrcE = 1;                                         expect_all("nhay/re",             2'b00,2'b00, 0,0,0,0,0, 1,1,0);

        idle(); apb_busy = 1;                                       expect_all("APB ban: dung 5 tang",2'b00,2'b00, 1,1,1,1,1, 0,0,0);
        idle(); apb_busy = 1; PCSrcE = 1;                           expect_all("APB ban + nhay",      2'b00,2'b00, 1,1,1,1,1, 1,1,0);
        idle(); apb_busy = 1; ResultSrcE = 2'b01; RdE = 5'd3;       expect_all("APB ban + load-use",  2'b00,2'b00, 1,1,1,1,1, 0,1,0);

        // ---------- 2. NGAU NHIEN ----------
        for (k = 0; k < 20000; k = k + 1) begin
            rnd = $urandom;
            Rs1E = rnd[4:0]   % 6; Rs2E = rnd[9:5]   % 6;      // thanh ghi nho 0..5 -> hay trung nhau
            Rs1D = rnd[14:10] % 6; Rs2D = rnd[19:15] % 6;
            rnd = $urandom;
            RdM = rnd[4:0] % 6; RdW = rnd[9:5] % 6; RdE = rnd[14:10] % 6;
            RegWriteM = rnd[15]; RegWriteW = rnd[16]; PCSrcE = rnd[17]; apb_busy = rnd[18];
            ResultSrcE = rnd[20:19];
            lu   = (ResultSrcE == 2'b01) && RdE != 0 && (RdE == Rs1D || RdE == Rs2D);
            busy = apb_busy;
            expect_all("ngau nhien",
                       ref_fwd(Rs1E, RdM, RegWriteM, RdW, RegWriteW), ref_fwd(Rs2E, RdM, RegWriteM, RdW, RegWriteW),
                       lu | busy, lu | busy, busy, busy, busy,
                       PCSrcE, lu | PCSrcE, 1'b0);
        end

        $display("==============================");
        $display("Da kiem tra %0d truong hop", total);
        if (errors == 0) $display("HAZARD UNIT TEST PASSED");
        else             $display("HAZARD UNIT TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end
endmodule
