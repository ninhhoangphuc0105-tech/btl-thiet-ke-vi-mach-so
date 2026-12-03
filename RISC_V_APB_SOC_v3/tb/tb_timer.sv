`timescale 1ns/1ps

module tb_timer;

    // =========================================================
    // CLOCK / RESET
    // =========================================================

    logic PCLK;
    logic PRESETn;

    // Dùng clock nhanh h?n trong simulation
    // ?? không ph?i ch? lâu.
    localparam time CLK_PERIOD = 10ns;

    always #(CLK_PERIOD/2) PCLK = ~PCLK;


    // =========================================================
    // APB SIGNALS
    // =========================================================

    logic [31:0] PADDR;
    logic [31:0] PWDATA;
    logic        PWRITE;
    logic        PSEL;
    logic        PENABLE;

    logic [31:0] PRDATA;
    logic        PREADY;
    logic        PSLVERR;


    // =========================================================
    // TIMER SIGNALS
    // =========================================================

    logic timer_irq;


    // =========================================================
    // DUT
    // =========================================================

    apb_timer dut (

        .PCLK    (PCLK),
        .PRESETn (PRESETn),

        .PADDR   (PADDR),
        .PWDATA  (PWDATA),
        .PWRITE  (PWRITE),
        .PSEL    (PSEL),
        .PENABLE (PENABLE),

        .PRDATA  (PRDATA),
        .PREADY  (PREADY),
        .PSLVERR (PSLVERR),

        .timer_irq (timer_irq)

    );


    // =========================================================
    // APB WRITE TASK
    // =========================================================

    task automatic apb_write(
        input logic [31:0] addr,
        input logic [31:0] data
    );

        begin

            // -------------------------
            // SETUP
            // -------------------------

            @(negedge PCLK);

            PADDR   = addr;
            PWDATA  = data;
            PWRITE  = 1'b1;
            PSEL    = 1'b1;
            PENABLE = 1'b0;

            @(negedge PCLK);

            // -------------------------
            // ACCESS
            // -------------------------

            PENABLE = 1'b1;

            @(negedge PCLK);

            // -------------------------
            // IDLE
            // -------------------------

            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;

        end

    endtask


    // =========================================================
    // APB READ TASK
    // =========================================================

    task automatic apb_read(
        input  logic [31:0] addr,
        output logic [31:0] data
    );

        begin

            // -------------------------
            // SETUP
            // -------------------------

            @(negedge PCLK);

            PADDR   = addr;
            PWDATA  = 32'b0;
            PWRITE  = 1'b0;
            PSEL    = 1'b1;
            PENABLE = 1'b0;

            @(negedge PCLK);

            // -------------------------
            // ACCESS
            // -------------------------

            PENABLE = 1'b1;

            @(negedge PCLK);

            data = PRDATA;

            // -------------------------
            // IDLE
            // -------------------------

            PSEL    = 1'b0;
            PENABLE = 1'b0;

        end

    endtask


    // =========================================================
    // VARIABLES
    // =========================================================

    logic [31:0] timer_value;
    logic [31:0] timer_status;


    // =========================================================
    // MAIN TEST
    // =========================================================

    initial begin

        // Initial state

        PCLK    = 1'b0;
        PRESETn = 1'b0;

        PADDR   = 32'b0;
        PWDATA  = 32'b0;
        PWRITE  = 1'b0;
        PSEL    = 1'b0;
        PENABLE = 1'b0;


        // =====================================================
        // RESET
        // =====================================================

        #50;

        PRESETn = 1'b1;

        $display("-----------------------------------------");
        $display("TIMER TEST START");
        $display("-----------------------------------------");


        // =====================================================
        // TEST 1
        // Check PREADY
        // =====================================================

        if (PREADY == 1'b0)
            $display("TIMER RESET CHECK PASSED");


        // =====================================================
        // TEST 2
        // LOAD = 5
        //
        // TIMER LOAD REGISTER
        // Address = 0x00
        // =====================================================

        $display("Writing TIMER LOAD = 5");

        apb_write(
            32'h0000_0000,
            32'h0000_0005
        );


        // =====================================================
        // TEST 3
        // Read VALUE
        // =====================================================

        apb_read(
            32'h0000_0004,
            timer_value
        );

        $display(
            "TIMER VALUE = %0d",
            timer_value
        );

        if (timer_value == 5)
            $display("TIMER LOAD VALUE PASSED");
        else
            $display("TIMER LOAD VALUE FAILED");


        // =====================================================
        // TEST 4
        // ENABLE TIMER
        //
        // CONTROL register
        // Address = 0x08
        //
        // bit 0 = enable
        // bit 1 = irq_enable
        // =====================================================

        $display("Enabling TIMER");

        apb_write(
            32'h0000_0008,
            32'h0000_0003
        );


        // =====================================================
        // TEST 5
        // Observe countdown
        // =====================================================

        $display("Waiting for TIMER countdown...");

        repeat (3) begin

            @(posedge PCLK);

            #1;

            apb_read(
                32'h0000_0004,
                timer_value
            );

            $display(
                "TIMER VALUE = %0d",
                timer_value
            );

        end


        // =====================================================
        // TEST 6
        // Wait until timeout
        // =====================================================

        $display("Waiting for TIMER TIMEOUT...");

        repeat (10)
            @(posedge PCLK);


        // =====================================================
        // TEST 7
        // Read STATUS
        //
        // STATUS address = 0x0C
        // bit 0 = timeout
        // =====================================================

        apb_read(
            32'h0000_000C,
            timer_status
        );

        $display(
            "TIMER STATUS = %h",
            timer_status
        );


        if (timer_status[0] == 1'b1)
            $display("TIMER TIMEOUT PASSED");
        else
            $display("TIMER TIMEOUT FAILED");


        // =====================================================
        // TEST 8
        // Check IRQ
        // =====================================================

        if (timer_irq == 1'b1)
            $display("TIMER IRQ PASSED");
        else
            $display("TIMER IRQ FAILED");


        // =====================================================
        // TEST 9
        // Clear TIMEOUT
        //
        // Write bit 0 = 1 to STATUS
        // =====================================================

        $display("Clearing TIMER TIMEOUT");

        apb_write(
            32'h0000_000C,
            32'h0000_0001
        );


        // Wait one clock
        @(posedge PCLK);

        #1;


        // =====================================================
        // TEST 10
        // Check STATUS after clear
        // =====================================================

        apb_read(
            32'h0000_000C,
            timer_status
        );

        $display(
            "TIMER STATUS AFTER CLEAR = %h",
            timer_status
        );


        if (timer_status[0] == 1'b0)
            $display("TIMER CLEAR PASSED");
        else
            $display("TIMER CLEAR FAILED");


        // =====================================================
        // FINISH
        // =====================================================

        $display("-----------------------------------------");
        $display("TIMER TEST FINISHED");
        $display("-----------------------------------------");

        $finish;

    end

endmodule