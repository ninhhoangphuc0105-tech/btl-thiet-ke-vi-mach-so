`timescale 1ns/1ps

module tb_uart;

    // =========================================================
    // CLOCK / RESET
    // =========================================================

    logic PCLK;
    logic PRESETn;

    // Clock 27 MHz
    localparam real CLK_PERIOD = 37.037;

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
    // UART SIGNALS
    // =========================================================

    logic uart_tx;


    // =========================================================
    // DUT
    // =========================================================

    apb_uart #(
        .CLK_FREQ  (27_000_000),
        .BAUD_RATE (115200)
    )
    dut (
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

        .uart_tx (uart_tx)
    );


    // =========================================================
    // TASK: APB WRITE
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
    // TASK: APB READ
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

    logic [31:0] status_data;

    integer i;


    // =========================================================
    // MAIN TEST
    // =========================================================

    initial begin

        // Initial values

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

        #200;

        PRESETn = 1'b1;

        $display("-----------------------------------------");
        $display("UART TEST START");
        $display("-----------------------------------------");


        // =====================================================
        // TEST 1
        // Check APB READY
        // =====================================================

        if (PREADY == 1'b0)
            $display("RESET READY CHECK PASSED");


        // =====================================================
        // TEST 2
        // Write character 'A'
        // ASCII A = 0x41
        // =====================================================

        $display("Writing character A = 0x41");

        apb_write(
            32'h0000_0000,
            32'h0000_0041
        );


        // =====================================================
        // Check UART BUSY
        // =====================================================

        #100;

        apb_read(
            32'h0000_0004,
            status_data
        );

        $display(
            "UART STATUS = %h",
            status_data
        );

        if (status_data[0] == 1'b1)
            $display("UART BUSY CHECK PASSED");
        else
            $display("UART BUSY CHECK FAILED");


        // =====================================================
        // Observe UART transmission
        // =====================================================

        $display("Waiting for UART transmission...");

        // 10 UART bits:
        // start + 8 data + stop
        //
        // At 115200 baud:
        // 1 bit ? 8.68 us
        //
        // 10 bits ? 86.8 us

        #100_000;


        // =====================================================
        // Read STATUS again
        // =====================================================

        apb_read(
            32'h0000_0004,
            status_data
        );

        $display(
            "UART STATUS AFTER TX = %h",
            status_data
        );

        if (status_data[0] == 1'b0)
            $display("UART TRANSMISSION COMPLETE PASSED");
        else
            $display("UART TRANSMISSION COMPLETE FAILED");


        // =====================================================
        // FINISH
        // =====================================================

        $display("-----------------------------------------");
        $display("UART TEST FINISHED");
        $display("-----------------------------------------");

        $finish;

    end

endmodule