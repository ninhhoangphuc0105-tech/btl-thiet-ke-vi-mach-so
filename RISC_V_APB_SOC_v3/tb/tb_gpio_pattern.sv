`timescale 1ns/1ps

// =====================================================================
// TESTBENCH GPIO: ghi lan luot 1010 va 0101 vao thanh ghi dau ra,
// kiem tra chan gpio_out dao trang thai, doc lai gpio_in, thanh ghi DIR.
// Giao thuc APB 2 pha viet bang task (SETUP roi ACCESS).
// =====================================================================
module tb_gpio_pattern;

    logic        PCLK = 1'b0;
    logic        PRESETn;
    logic [31:0] PADDR, PWDATA, PRDATA;
    logic        PWRITE, PSEL, PENABLE, PREADY, PSLVERR;
    logic [31:0] gpio_out, gpio_dir, gpio_in;

    apb_gpio dut (
        .PCLK(PCLK), .PRESETn(PRESETn),
        .PADDR(PADDR), .PWDATA(PWDATA), .PWRITE(PWRITE),
        .PSEL(PSEL), .PENABLE(PENABLE),
        .PRDATA(PRDATA), .PREADY(PREADY), .PSLVERR(PSLVERR),
        .gpio_out(gpio_out), .gpio_dir(gpio_dir), .gpio_in(gpio_in)
    );

    always #5 PCLK = ~PCLK;

    integer errors = 0;

    task automatic apb_write(input [31:0] addr, input [31:0] data);
        begin
            @(negedge PCLK);                       // SETUP
            PADDR = addr; PWDATA = data; PWRITE = 1'b1; PSEL = 1'b1; PENABLE = 1'b0;
            @(negedge PCLK);                       // ACCESS
            PENABLE = 1'b1;
            @(posedge PCLK);                       // slave lay mau o suon len nay
            #1;
            @(negedge PCLK);                       // ket thuc giao dich
            PSEL = 1'b0; PENABLE = 1'b0; PWRITE = 1'b0;
        end
    endtask

    task automatic apb_read(input [31:0] addr, output [31:0] data);
        begin
            @(negedge PCLK);
            PADDR = addr; PWRITE = 1'b0; PSEL = 1'b1; PENABLE = 1'b0;
            @(negedge PCLK);
            PENABLE = 1'b1;
            #1;
            data = PRDATA;                         // PRDATA hop le trong pha ACCESS
            @(negedge PCLK);
            PSEL = 1'b0; PENABLE = 1'b0;
        end
    endtask

    task automatic expect_out(input [31:0] exp, input string what);
        begin
            if (gpio_out !== exp) begin
                $display("LOI  %s: gpio_out = 0x%08h, mong doi 0x%08h", what, gpio_out, exp);
                errors++;
            end else
                $display("PASS %s: gpio_out = 0x%08h", what, gpio_out);
        end
    endtask

    logic [31:0] rd;

    initial begin
        PRESETn = 1'b0; PADDR = 0; PWDATA = 0; PWRITE = 0; PSEL = 0; PENABLE = 0;
        gpio_in = 32'h0000_00C3;
        repeat (3) @(posedge PCLK);
        #1 PRESETn = 1'b1;

        expect_out(32'h0, "sau reset");

        apb_write(32'h00, 32'h0000_000A);  expect_out(32'h0000_000A, "ghi 1010");
        apb_write(32'h00, 32'h0000_0005);  expect_out(32'h0000_0005, "ghi 0101 (dao het bit)");
        apb_write(32'h00, 32'h0000_000A);  expect_out(32'h0000_000A, "ghi lai 1010");
        apb_write(32'h00, 32'hAAAA_AAAA);  expect_out(32'hAAAA_AAAA, "ghi AAAAAAAA");
        apb_write(32'h00, 32'h5555_5555);  expect_out(32'h5555_5555, "ghi 55555555");

        // thanh ghi DIR
        apb_write(32'h04, 32'h0000_00FF);
        if (gpio_dir !== 32'h0000_00FF) begin $display("LOI  gpio_dir = 0x%08h", gpio_dir); errors++; end
        else $display("PASS ghi DIR");

        // doc DIR va doc DATA (DATA doc ve gpio_in)
        apb_read(32'h04, rd);
        if (rd !== 32'h0000_00FF) begin $display("LOI  doc DIR = 0x%08h", rd); errors++; end
        else $display("PASS doc DIR = 0x%08h", rd);

        apb_read(32'h00, rd);
        if (rd !== 32'h0000_00C3) begin $display("LOI  doc DATA = 0x%08h, mong doi gpio_in 0x000000C3", rd); errors++; end
        else $display("PASS doc DATA = gpio_in = 0x%08h", rd);

        // dia chi khong ton tai: khong duoc doi gpio_out
        apb_write(32'h40, 32'hDEAD_BEEF);
        expect_out(32'h5555_5555, "ghi dia chi la khong lam doi gpio_out");

        // reset dua gpio_out ve 0
        #3 PRESETn = 1'b0; #1;
        expect_out(32'h0, "reset giua chung");
        PRESETn = 1'b1;

        $display("==============================");
        if (errors == 0) $display("GPIO PATTERN TEST PASSED");
        else             $display("GPIO PATTERN TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end

endmodule
