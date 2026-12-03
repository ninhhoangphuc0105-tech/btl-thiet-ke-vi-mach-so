`timescale 1ns/1ps

module tb_apb_decoder;

    logic [31:0] PADDR;
    logic        PSEL;

    logic PSEL_GPIO;
    logic PSEL_UART;
    logic PSEL_TIMER;


    apb_decoder dut (

        .PADDR(PADDR),
        .PSEL(PSEL),

        .PSEL_GPIO(PSEL_GPIO),
        .PSEL_UART(PSEL_UART),
        .PSEL_TIMER(PSEL_TIMER)

    );


    initial begin

        PADDR = 32'd0;
        PSEL  = 1'b0;

        #10;


        // ================================================
        // GPIO
        // ================================================

        PSEL  = 1'b1;
        PADDR = 32'h0000_0100;

        #10;

        if ((PSEL_GPIO == 1'b1) &&
            (PSEL_UART == 1'b0) &&
            (PSEL_TIMER == 1'b0))

            $display("GPIO DECODE PASSED");

        else

            $display("GPIO DECODE FAILED");


        // ================================================
        // UART
        // ================================================

        PADDR = 32'h0000_0200;

        #10;

        if ((PSEL_GPIO == 1'b0) &&
            (PSEL_UART == 1'b1) &&
            (PSEL_TIMER == 1'b0))

            $display("UART DECODE PASSED");

        else

            $display("UART DECODE FAILED");


        // ================================================
        // TIMER
        // ================================================

        PADDR = 32'h0000_0300;

        #10;

        if ((PSEL_GPIO == 1'b0) &&
            (PSEL_UART == 1'b0) &&
            (PSEL_TIMER == 1'b1))

            $display("TIMER DECODE PASSED");

        else

            $display("TIMER DECODE FAILED");


        // ================================================
        // INVALID ADDRESS
        // ================================================

        PADDR = 32'h0000_0400;

        #10;

        if ((PSEL_GPIO == 1'b0) &&
            (PSEL_UART == 1'b0) &&
            (PSEL_TIMER == 1'b0))

            $display("INVALID ADDRESS PASSED");

        else

            $display("INVALID ADDRESS FAILED");


        // ================================================
        // PSEL = 0
        // ================================================

        PSEL = 1'b0;

        PADDR = 32'h0000_0100;

        #10;

        if ((PSEL_GPIO == 1'b0) &&
            (PSEL_UART == 1'b0) &&
            (PSEL_TIMER == 1'b0))

            $display("PSEL DISABLE PASSED");

        else

            $display("PSEL DISABLE FAILED");


        $display("");
        $display("==============================");
        $display("APB DECODER TEST FINISHED");
        $display("==============================");

        $finish;

    end

endmodule