`timescale 1ns/1ps
// Testbench toan he thong. Chon chuong trinh: +PROG=t1_cpu.mem  va  +TEST=cpu | apb
module tb_soc;
    localparam UART_DIV = 16;                    // phai khop voi soc_top
    logic clk = 0, rst = 1;
    logic [31:0] gpio_out, Result;
    logic uart_tx, timer_irq;
    logic [4:0] dbg_addr = 5'd10;

    soc_top #(.UART_DIV(UART_DIV)) dut (
        .clk(clk), .rst(rst), .gpio_in(32'h0000_00A5),
        .gpio_out(gpio_out), .uart_tx(uart_tx), .timer_irq(timer_irq),
        .testRegAddress(dbg_addr), .Result(Result)
    );

    always #10 clk = ~clk;                       // 50 MHz

    // ---------- tien ich ----------
    function [31:0] ram_w(input [16:0] a);
        ram_w = {dut.u_ram.ram_array[a+3], dut.u_ram.ram_array[a+2],
                 dut.u_ram.ram_array[a+1], dut.u_ram.ram_array[a]};
    endfunction
    function [31:0] xreg(input integer n);
        xreg = dut.u_cpu.u_orange.RegFile.register_file[n];
    endfunction

    integer errors = 0;
    task check(input [255:0] name, input [31:0] got, input [31:0] exp);
        if (got !== exp) begin
            $display("  FAIL  %0s: got %h, expected %h", name, got, exp); errors = errors + 1;
        end else $display("  PASS  %0s = %h", name, got);
    endtask

    // ---------- monitor UART ----------
    reg [7:0] ch; integer i, uart_count = 0; reg [7:0] uart_str [0:7];
    initial begin
        forever begin
            @(negedge uart_tx);
            repeat (UART_DIV*3/2) @(posedge clk);
            for (i = 0; i < 8; i = i + 1) begin
                ch[i] = uart_tx; repeat (UART_DIV) @(posedge clk);
            end
            $display("[%0t] UART nhan: '%c' (0x%02h)", $time, ch, ch);
            if (uart_count < 8) uart_str[uart_count] = ch;
            uart_count = uart_count + 1;
        end
    end

    // ---------- kiem tra giao thuc / stall (thay cho assert) ----------
    reg psel_d, stall_d; reg [31:0] paddr_d, pc_d;
    integer stall_run = 0, max_stall = 0, total_stall = 0, proto_err = 0, irq_seen = 0;
    always @(posedge clk) if (!rst) begin
        if (dut.PENABLE && !psel_d)              begin $display("[%0t] LOI: PENABLE len khi PSEL chua len", $time); proto_err = proto_err + 1; end
        if (dut.PENABLE && psel_d && dut.PADDR !== paddr_d) begin $display("[%0t] LOI: PADDR doi trong ACCESS", $time); proto_err = proto_err + 1; end
        if (stall_d && dut.u_cpu.pc_out !== pc_d) begin $display("[%0t] LOI: PC doi trong luc stall", $time); proto_err = proto_err + 1; end
        if (dut.stall && dut.u_cpu.u_orange.WE3) begin $display("[%0t] LOI: regfile cho ghi trong luc stall", $time); proto_err = proto_err + 1; end
        if ((dut.PSEL_GPIO + dut.PSEL_UART + dut.PSEL_TIMER) > 1) begin $display("[%0t] LOI: nhieu PSEL cung luc", $time); proto_err = proto_err + 1; end
        if (dut.stall) begin stall_run = stall_run + 1; total_stall = total_stall + 1; if (stall_run > max_stall) max_stall = stall_run; end
        else stall_run = 0;
        if (timer_irq) irq_seen = irq_seen + 1;
        psel_d <= dut.PSEL; paddr_d <= dut.PADDR; pc_d <= dut.u_cpu.pc_out; stall_d <= dut.stall;
    end

    // ---------- kich ban ----------
    reg [255:0] test; integer cyc;
    initial begin
        if (!$value$plusargs("TEST=%s", test)) test = "apb";
        $dumpfile("soc.vcd"); $dumpvars(0, tb_soc);
        #95 rst = 0;

        if (test == "cpu") begin
            repeat (200) @(posedge clk);
            $display("=== TEST 1: CPU + RAM ===");
            check("x1  tong 1..10",    xreg(1),  32'd55);
            check("x5  lw lai",        xreg(5),  32'd55);
            check("RAM[0x100]",        ram_w(17'h100), 32'd55);
            check("x7  lbu",           xreg(7),  32'h0000_00FF);
            check("x8  lb (mo rong dau)", xreg(8), 32'hFFFF_FFFF);
            check("x9  slt co dau",    xreg(9),  32'd1);
            check("x10 sltu khong dau",xreg(10), 32'd0);
            check("x11 lui",           xreg(11), 32'h1234_5000);
            check("so lan stall",      total_stall, 0);
        end else begin
            cyc = 0;
            while (ram_w(17'h200) !== 32'h123 && cyc < 20000) begin @(posedge clk); cyc = cyc + 1; end
            repeat (UART_DIV*12) @(posedge clk);          // cho UART gui not ky tu cuoi
            $display("=== TEST 2: APB (GPIO/Timer/UART) + stall === (xong sau %0d chu ky)", cyc);
            check("co hoan thanh RAM[0x200]", ram_w(17'h200), 32'h123);
            check("GPIO_OUT (chan)",   gpio_out, 32'h5A);
            check("x7  doc lai GPIO_OUT", xreg(7), 32'h5A);
            check("x8  GPIO_IN",       xreg(8),  32'hA5);
            check("timer chay: x13 > x10", (xreg(13) > xreg(10)), 32'd1);
            check("timer irq phat ra", (irq_seen > 0), 32'd1);
            check("so ky tu UART",     uart_count, 32'd3);
            check("UART 'A'", uart_str[0], 32'h41);
            check("UART 'B'", uart_str[1], 32'h42);
            check("UART 'C'", uart_str[2], 32'h43);
            check("x18 dia chi sai doc ra 0", xreg(18), 32'd0);
            $display("  INFO  tong chu ky stall = %0d, stall dai nhat = %0d chu ky", total_stall, max_stall);
            if (max_stall < UART_DIV*5) begin
                $display("  FAIL  stall dai nhat qua ngan (UART khong tao wait state?)"); errors = errors + 1;
            end
        end
        check("loi giao thuc/stall", proto_err, 0);
        if (errors == 0) $display("*** TAT CA PASS ***"); else $display("*** CO %0d LOI ***", errors);
        $finish;
    end
    initial begin #3000000 $display("TIMEOUT - he thong bi treo!"); $finish; end
endmodule
