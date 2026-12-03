`timescale 1ns/1ps

// =====================================================================
// TESTBENCH SoC: chay chuong trinh trong instr_rom (program/program.S)
// Kiem tra tu dong:
//   1. gpio_out di qua 0xA5 -> 0x3C -> 0xFF
//   2. UART gui dung chuoi "HI!"
//   3. timer_irq len 1 roi ve 0
//   4. Stall: khi CPU dang cho APB thi PC KHONG doi
//   5. Giao thuc APB: SETUP (PSEL=1,PENABLE=0) dung 1 chu ky roi ACCESS (PENABLE=1)
// Hang so UART duoc thu nho de mo phong nhanh: 1 bit = 10 chu ky clk.
// =====================================================================
module tb_soc;

    localparam integer CLK_FREQ   = 1_000_000;          // gia lap
    localparam integer BAUD_RATE  = 100_000;            // -> 10 clk / bit
    localparam integer CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;
    localparam real    CLK_PERIOD = 10.0;               // ns
    localparam integer UART_WAIT  = 2;                  // UART giu PREADY=0 them 2 chu ky
    localparam string  ROM_FILE   = "program.mem";      // Vivado copies the init file from sim_1 to the XSim run directory.
    localparam real    BIT_TIME   = CLK_PERIOD * CLKS_PER_BIT;

    logic        clk;
    logic        reset;
    logic [31:0] gpio_in;
    logic [31:0] gpio_out;
    logic        uart_tx;
    logic        timer_irq;

    soc_top #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE),
        .UART_WAIT_CYCLES (UART_WAIT),
        .ROM_INIT_FILE (ROM_FILE)
    ) dut (
        .clk       (clk),
        .reset     (reset),
        .gpio_in   (gpio_in),
        .gpio_out  (gpio_out),
        .uart_tx   (uart_tx),
        .timer_irq (timer_irq)
    );

    // ---------------- clock ----------------
    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // ---------------- ket qua kiem tra ----------------
    integer errors = 0;
    string  uart_str = "";
    logic [31:0] gpio_hist [0:7];
    integer gpio_cnt = 0;
    logic   irq_seen = 1'b0;
    logic   irq_fell_after = 1'b0;

    // ---------------- 1. theo doi GPIO ----------------
    always @(gpio_out) begin
        if (!reset && gpio_cnt < 8) begin
            gpio_hist[gpio_cnt] = gpio_out;
            gpio_cnt = gpio_cnt + 1;
            $display("[%0t] GPIO_OUT = 0x%08h", $time, gpio_out);
        end
    end

    // ---------------- 2. bo thu UART (lay mau giua bit) ----------------
    logic [7:0] rx_byte;
    initial begin
        forever begin
            @(negedge uart_tx);                  // start bit
            #(BIT_TIME * 1.5);                   // toi giua bit data 0
            for (int i = 0; i < 8; i++) begin
                rx_byte[i] = uart_tx;            // LSB truoc
                #(BIT_TIME);
            end
            if (uart_tx !== 1'b1) begin
                $display("[%0t] LOI: stop bit khong phai 1", $time);
                errors++;
            end
            uart_str = {uart_str, string'(rx_byte)};
            $display("[%0t] UART nhan: '%c' (0x%02h)", $time, rx_byte, rx_byte);
        end
    end

    // ---------------- 3. theo doi IRQ ----------------
    always @(posedge timer_irq) if (!reset) begin
        irq_seen = 1'b1;
        $display("[%0t] timer_irq = 1", $time);
    end
    always @(negedge timer_irq) if (irq_seen && !reset) begin
        irq_fell_after = 1'b1;
        $display("[%0t] timer_irq = 0", $time);
    end

    // ---------------- 4. kiem tra STALL: PC dung yen khi stall ----------------
    logic [31:0] pc_prev;
    logic        stall_prev;
    integer      stall_cycles = 0;
    always @(posedge clk) begin
        if (!reset) begin
            if (stall_prev && (dut.debug_pc !== pc_prev)) begin
                $display("[%0t] LOI: PC doi (0x%h -> 0x%h) trong luc stall", $time, pc_prev, dut.debug_pc);
                errors++;
            end
            if (dut.debug_stall) stall_cycles++;
        end
        pc_prev    <= dut.debug_pc;
        stall_prev <= dut.debug_stall;
    end

    // ---------------- 5. kiem tra pha APB ----------------
    logic psel_prev, penable_prev, pready_prev;
    always @(posedge clk) begin
        if (!reset) begin
            // PENABLE chi duoc len khi chu ky truoc do dang PSEL=1,PENABLE=0 (SETUP)
            if (dut.PENABLE && !(psel_prev && !penable_prev)) begin
                // cho phep ACCESS keo dai neu slave chua ready (PREADY=0)
                if (!(psel_prev && penable_prev && !pready_prev)) begin
                    $display("[%0t] LOI: PENABLE=1 ma khong co pha SETUP truoc do", $time);
                    errors++;
                end
            end
            if (dut.PENABLE && !dut.PSEL) begin
                $display("[%0t] LOI: PENABLE=1 khi PSEL=0", $time);
                errors++;
            end
        end
        psel_prev    <= dut.PSEL;
        penable_prev <= dut.PENABLE;
        pready_prev  <= dut.PREADY;
    end

    // ---------------- 6. dem wait state cua UART ----------------
    integer uart_xfers = 0;
    integer uart_waits = 0;
    always @(posedge clk) begin
        if (!reset && dut.PSEL_UART && dut.PENABLE) begin
            if (dut.PREADY) uart_xfers++;
            else            uart_waits++;
        end
    end

    // ---------------- ky thuat: log moi giao dich APB ----------------
    always @(posedge clk) if (!reset && dut.PSEL && dut.PENABLE && dut.PREADY)
        $display("[%0t] APB %s addr=0x%03h %s=0x%08h  (PC=0x%03h)", $time,
                 dut.PWRITE ? "WRITE" : "READ ", dut.PADDR[11:0],
                 dut.PWRITE ? "wdata" : "rdata",
                 dut.PWRITE ? dut.PWDATA : dut.PRDATA,
                 dut.debug_pc[11:0]);

    // ---------------- kich ban chinh ----------------
    initial begin
        gpio_in = 32'h0000_003C;
        reset   = 1'b1;
        repeat (5) @(posedge clk);
        #1 reset = 1'b0;

        // cho chuong trinh chay xong (gpio_out = 0xFF) hoac timeout
        fork : wait_done
            begin wait (gpio_out == 32'h0000_00FF); #(CLK_PERIOD*20); end
            begin #(CLK_PERIOD*20000); $display("LOI: TIMEOUT - chuong trinh khong chay toi cuoi"); errors++; end
        join_any
        disable wait_done;

        // ---------- cham diem ----------
        if (!(gpio_cnt == 3 && gpio_hist[0] === 32'hA5 && gpio_hist[1] === 32'h3C && gpio_hist[2] === 32'hFF)) begin
            $display("LOI GPIO: lich su gpio_out sai (so lan doi = %0d)", gpio_cnt); errors++;
        end else $display("PASS GPIO : 0xA5 -> 0x3C -> 0xFF");

        if (uart_str != "HI!") begin
            $display("LOI UART: nhan '%s', mong doi 'HI!'", uart_str); errors++;
        end else $display("PASS UART : \"%s\"", uart_str);

        if (!(irq_seen && irq_fell_after)) begin
            $display("LOI TIMER: irq_seen=%b irq_fell=%b", irq_seen, irq_fell_after); errors++;
        end else $display("PASS TIMER: irq len roi xoa duoc");

        if (stall_cycles == 0) begin
            $display("LOI STALL: khong thay chu ky stall nao"); errors++;
        end else $display("PASS STALL: %0d chu ky stall, PC dung yen dung nhip", stall_cycles);

        if (uart_xfers == 0 || uart_waits !== UART_WAIT * uart_xfers) begin
            $display("LOI WAIT: %0d giao dich UART, %0d chu ky cho (mong doi %0d)", uart_xfers, uart_waits, UART_WAIT*uart_xfers); errors++;
        end else $display("PASS WAIT : %0d giao dich UART, moi giao dich cho dung %0d chu ky (PREADY=0)", uart_xfers, UART_WAIT);

        $display("==============================");
        if (errors == 0) $display("SOC TEST PASSED");
        else             $display("SOC TEST FAILED (%0d loi)", errors);
        $display("==============================");
        $finish;
    end

endmodule
