`timescale 1ns/1ps

module tb_gpio;

    logic        PCLK;
    logic        PRESETn;

    logic [31:0] PADDR;
    logic [31:0] PWDATA;
    logic        PWRITE;
    logic        PSEL;
    logic        PENABLE;

    logic [31:0] PRDATA;
    logic        PREADY;
    logic        PSLVERR;

    logic [31:0] gpio_out;
    logic [31:0] gpio_dir;

    logic [31:0] gpio_in;


    apb_gpio dut (

        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .PADDR(PADDR),
        .PWDATA(PWDATA),
        .PWRITE(PWRITE),
        .PSEL(PSEL),
        .PENABLE(PENABLE),

        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .PSLVERR(PSLVERR),

        .gpio_out(gpio_out),
        .gpio_dir(gpio_dir),

        .gpio_in(gpio_in)

    );


    // Clock
    initial PCLK = 1'b0;

    always #5 PCLK = ~PCLK;


    initial begin

        // =============================================
        // RESET
        // =============================================

        PRESETn = 1'b0;

        PADDR   = 32'd0;
        PWDATA  = 32'd0;
        PWRITE  = 1'b0;
        PSEL    = 1'b0;
        PENABLE = 1'b0;

        gpio_in = 32'hA5A5A5A5;

        #20;

        PRESETn = 1'b1;


        // =============================================
        // WRITE DATA
        // =============================================

        @(negedge PCLK);

        PADDR   = 32'h00;
        PWDATA  = 32'h00000001;
        PWRITE  = 1'b1;
        PSEL    = 1'b1;
        PENABLE = 1'b0;


        @(negedge PCLK);

        PENABLE = 1'b1;


        @(posedge PCLK);

        #1;

        if (gpio_out == 32'h00000001)

            $display("GPIO DATA WRITE PASSED");

        else

            $display("GPIO DATA WRITE FAILED");


        // =============================================
        // WRITE DIR
        // =============================================

        @(negedge PCLK);

        PADDR  = 32'h04;
        PWDATA = 32'hFFFFFFFF;


        @(posedge PCLK);

        #1;

        if (gpio_dir == 32'hFFFFFFFF)

            $display("GPIO DIR WRITE PASSED");

        else

            $display("GPIO DIR WRITE FAILED");


        // =============================================
        // READ DIR
        // =============================================

        @(negedge PCLK);

        PWRITE  = 1'b0;
        PADDR   = 32'h04;


        @(posedge PCLK);

        #1;

        if (PRDATA == 32'hFFFFFFFF)

            $display("GPIO DIR READ PASSED");

        else

            $display("GPIO DIR READ FAILED");


        // =============================================
        // END
        // =============================================

        PSEL    = 1'b0;
        PENABLE = 1'b0;

        #20;

        $display("");
        $display("==============================");
        $display("GPIO TEST FINISHED");
        $display("==============================");

        $finish;

    end

endmodule