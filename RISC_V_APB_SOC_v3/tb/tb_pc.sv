`timescale 1ns/1ps

// =====================================================================
// TESTBENCH PC (tang Fetch) - tu cham diem
//  reset -> 0 ; +4 moi chu ky ; enable=0 giu nguyen ; re (PCSrcE) ; JALR ; reset uu tien
// =====================================================================
module tb_pc;

    logic        clk = 0, reset = 1, enable = 1, PCSrcE = 0, JALRinstr = 0;
    logic [31:0] PCTargetE = 0, ALUResultE = 0, PCPlus4F, PCF;
    integer errors = 0;

    PC dut (.clk(clk), .reset(reset), .enable(enable), .PCTargetE(PCTargetE), .PCSrcE(PCSrcE),
            .JALRinstr(JALRinstr), .ALUResultE(ALUResultE), .PCPlus4F(PCPlus4F), .PCF(PCF));

    always #5 clk = ~clk;

    task automatic chk(input string name, input [31:0] exp_pc);
        begin
            if (PCF !== exp_pc) begin
                $display("LOI  %s: PCF = 0x%08h, mong doi 0x%08h", name, PCF, exp_pc);
                errors++;
            end else
                $display("OK   %s: PCF = 0x%08h", name, PCF);
        end
    endtask

    // dat tin hieu o suon xuong, kiem tra ngay sau suon len ke tiep
    task automatic step(input string name, input [31:0] exp_pc);
        begin
            @(posedge clk); #1;
            chk(name, exp_pc);
            @(negedge clk);
        end
    endtask

    initial begin
        // reset: giu 3 chu ky
        repeat (3) @(posedge clk);
        #1 chk("trong reset", 32'h0);
        @(negedge clk);
        reset = 0;
        step("tien +4 (1)", 32'h4);
        if (PCPlus4F !== 32'h8) begin $display("LOI  PCPlus4F = 0x%08h, mong doi 0x8", PCPlus4F); errors++; end
        step("tien +4 (2)", 32'h8);
        step("tien +4 (3)", 32'hC);

        // enable = 0: giu nguyen nhieu chu ky, ke ca khi co lenh nhay
        enable = 0;
        step("enable=0 (1)", 32'hC);
        PCSrcE = 1; PCTargetE = 32'h100;
        step("enable=0 + re: van giu", 32'hC);
        step("enable=0 (3)", 32'hC);
        PCSrcE = 0; enable = 1;
        step("het stall, tiep tuc", 32'h10);

        // re
        PCSrcE = 1; PCTargetE = 32'h0000_0080; JALRinstr = 0;
        step("re toi 0x80", 32'h80);
        PCSrcE = 0;
        step("sau re +4", 32'h84);

        // re lui (dia chi am)
        PCSrcE = 1; PCTargetE = 32'h0000_0020;
        step("re lui toi 0x20", 32'h20);
        PCSrcE = 0;

        // JALR: dia chi = ALUResultE voi 2 bit thap xoa
        PCSrcE = 1; JALRinstr = 1; ALUResultE = 32'h0000_0143; PCTargetE = 32'hDEAD_0000;
        step("JALR 0x143 -> 0x140", 32'h140);
        PCSrcE = 0; JALRinstr = 0;
        step("sau JALR +4", 32'h144);

        // reset uu tien hon enable va re
        PCSrcE = 1; PCTargetE = 32'h200; enable = 1; reset = 1;
        step("reset uu tien", 32'h0);
        PCSrcE = 0; reset = 0;
        step("sau reset +4", 32'h4);

        // reset giua chung khi enable = 0
        enable = 0; reset = 1;
        step("reset khi enable=0", 32'h0);
        reset = 0; enable = 1;
        step("chay lai", 32'h4);

        $display("==============================");
        if (errors == 0) $display("PC TEST PASSED");
        else             $display("PC TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end
endmodule
