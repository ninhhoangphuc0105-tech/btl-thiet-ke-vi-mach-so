`timescale 1ns/1ps

module tb_apb_master;

    logic PCLK;
    logic PRESETn;

    logic        req;
    logic        write;
    logic [31:0] addr;
    logic [31:0] wdata;

    logic [31:0] rdata;
    logic        done;
    logic        stall;

    logic [31:0] PADDR;
    logic [31:0] PWDATA;
    logic        PWRITE;
    logic        PSEL;
    logic        PENABLE;

    logic [31:0] PRDATA;
    logic        PREADY;
    logic        PSLVERR;

    apb_master dut (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .req(req),
        .write(write),
        .addr(addr),
        .wdata(wdata),
        .rdata(rdata),
        .done(done),
        .stall(stall),
        .PADDR(PADDR),
        .PWDATA(PWDATA),
        .PWRITE(PWRITE),
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .PSLVERR(PSLVERR)
    );

    initial PCLK = 1'b0;
    always #5 PCLK = ~PCLK;

    initial begin
        PRESETn = 1'b0;
        req     = 1'b0;
        write   = 1'b0;
        addr    = 32'd0;
        wdata   = 32'd0;
        PRDATA  = 32'd0;
        PREADY  = 1'b0;
        PSLVERR = 1'b0;

        #20;
        PRESETn = 1'b1;

        // =================================================
        // TEST 1: WRITE TRANSACTION
        // =================================================
        @(negedge PCLK);
        req   = 1'b1;
        write = 1'b1;
        addr  = 32'h0000_0100;
        wdata = 32'h0000_0055;

        // Sườn lên 1: Chuyển từ IDLE -> SETUP
        @(posedge PCLK);
        #1;
        req = 1'b0;

        if ((PSEL == 1'b1) && (PENABLE == 1'b0))
            $display("TEST 1 SETUP PASSED");
        else
            $display("TEST 1 SETUP FAILED");

        // Sườn lên 2: Chuyển từ SETUP -> ACCESS (Slave báo PREADY = 1)
        PREADY = 1'b1;
        @(posedge PCLK);
        #1;

        if ((PSEL == 1'b1) &&
            (PENABLE == 1'b1) &&
            (PADDR == 32'h0000_0100) &&
            (PWDATA == 32'h0000_0055) &&
            (PWRITE == 1'b1))
            $display("TEST 1 ACCESS PASSED");
        else
            $display("TEST 1 ACCESS FAILED");

        if (done == 1'b1)
            $display("TEST 1 DONE PASSED");
        else
            $display("TEST 1 DONE FAILED");

        // Sườn lên 3: Kết thúc giao dịch, quay về IDLE
        @(posedge PCLK);
        #1;
        PREADY = 1'b0;

        // =================================================
        // TEST 2: STALL (Wait States)
        // =================================================
        @(negedge PCLK);
        req   = 1'b1;
        write = 1'b0;
        addr  = 32'h0000_0200;
        wdata = 32'd0;

        // Sườn lên 1: IDLE -> SETUP
        @(posedge PCLK);
        #1;
        req = 1'b0;

        // Sườn lên 2: SETUP -> ACCESS (PREADY vẫn = 0)
        @(posedge PCLK);
        #1;

        if (stall == 1'b1)
            $display("TEST 2 STALL PASSED");
        else
            $display("TEST 2 STALL FAILED");

        // Giữ PREADY = 0 thêm 3 chu kỳ
        repeat (3) begin
            @(posedge PCLK);
            #1;
            if (stall != 1'b1)
                $display("TEST 2 STALL HOLD FAILED");
        end

        // Slave trả lời trong pha ACCESS
        @(negedge PCLK);
        PREADY = 1'b1;
        PRDATA = 32'h12345678;
        #1;

        if (done == 1'b1)
            $display("TEST 2 DONE PASSED");
        else
            $display("TEST 2 DONE FAILED");

        if (rdata == 32'h12345678)
            $display("TEST 2 READ DATA PASSED");
        else
            $display("TEST 2 READ DATA FAILED");

        @(posedge PCLK);
        #1;
        PREADY = 1'b0;

        #20;
        $display("");
        $display("==============================");
        $display("APB MASTER TEST FINISHED");
        $display("==============================");
        $finish;
    end

endmodule