`timescale 1ns/1ps

// =====================================================================
// SoC TOP: RISC-V 32-bit (don chu ky, co STALL) + APB (GPIO, UART, TIMER)
//
//   instr_rom --instruction--> riscv_core --mem_*--> apb_master --APB--> slaves
//                                  ^                      |
//                                  +---- mem_ready/rdata -+   (stall khi cho)
//
// Memory map (decoder dung PADDR[11:8]):
//   0x100 GPIO | 0x200 UART | 0x300 TIMER | dia chi khac -> PSLVERR (khong treo CPU)
// =====================================================================
module soc_top #(
    parameter integer CLK_FREQ  = 27_000_000,   // tan so clk (Hz) -> tinh toc do baud UART
    parameter integer BAUD_RATE = 115200,
    parameter integer UART_WAIT_CYCLES = 0,     // wait state cua UART (de test PREADY cham)
    parameter string  ROM_INIT_FILE = ""         // "" = dung chuong trinh nhung san; hoac duong dan file .mem
) (
    input  logic        clk,
    input  logic        reset,         // active-high

    input  logic [31:0] gpio_in,
    output logic [31:0] gpio_out,

    output logic        uart_tx,

    output logic        timer_irq
);

    // ------------------------------------------------------------
    // Instruction fetch
    // ------------------------------------------------------------
    logic [31:0] instr_addr;
    logic [31:0] instruction;

    // ------------------------------------------------------------
    // CPU <-> APB MASTER
    // ------------------------------------------------------------
    logic        mem_valid;     // CPU yeu cau truy cap du lieu (LW/SW)
    logic        mem_write;
    logic [31:0] mem_addr;
    logic [31:0] mem_wdata;
    logic [31:0] mem_rdata;
    logic        mem_ready;     // APB master bao xong

    logic        apb_stall;     // chi de xem song (core tu tinh stall tu mem_valid & ~mem_ready)

    // debug (xem tren waveform)
    logic [31:0] debug_pc;
    logic [31:0] debug_alu_result;
    logic        debug_stall;

    // ------------------------------------------------------------
    // APB bus
    // ------------------------------------------------------------
    logic [31:0] PADDR, PWDATA, PRDATA;
    logic        PWRITE, PSEL, PENABLE, PREADY, PSLVERR;

    logic        PSEL_GPIO, PSEL_UART, PSEL_TIMER;

    logic [31:0] gpio_prdata,  uart_prdata,  timer_prdata;
    logic        gpio_pready,  uart_pready,  timer_pready;
    logic        gpio_pslverr, uart_pslverr, timer_pslverr;

    logic [31:0] gpio_dir;      // chua dung de dieu khien chan, de noi cho day du cong

    // ------------------------------------------------------------
    // Instruction ROM
    // ------------------------------------------------------------
    instr_rom #(.INIT_FILE(ROM_INIT_FILE)) u_rom (
        .addr (instr_addr),
        .data (instruction)
    );

    // ------------------------------------------------------------
    // RISC-V core
    // ------------------------------------------------------------
    riscv_core u_core (
        .clk              (clk),
        .reset            (reset),

        .instr_addr       (instr_addr),
        .instruction      (instruction),

        .mem_valid        (mem_valid),
        .mem_write        (mem_write),
        .mem_addr         (mem_addr),
        .mem_wdata        (mem_wdata),
        .mem_rdata        (mem_rdata),
        .mem_ready        (mem_ready),

        .debug_pc         (debug_pc),
        .debug_alu_result (debug_alu_result),
        .debug_stall      (debug_stall)
    );

    // ------------------------------------------------------------
    // APB master
    // ------------------------------------------------------------
    apb_master u_apb_master (
        .PCLK    (clk),
        .PRESETn (~reset),

        .req     (mem_valid),
        .write   (mem_write),
        .addr    (mem_addr),
        .wdata   (mem_wdata),

        .rdata   (mem_rdata),
        .done    (mem_ready),
        .stall   (apb_stall),

        .PADDR   (PADDR),
        .PWDATA  (PWDATA),
        .PWRITE  (PWRITE),
        .PSEL    (PSEL),
        .PENABLE (PENABLE),

        .PRDATA  (PRDATA),
        .PREADY  (PREADY),
        .PSLVERR (PSLVERR)
    );

    // ------------------------------------------------------------
    // APB decoder (chi tao PSEL cho tung slave)
    // ------------------------------------------------------------
    apb_decoder u_apb_decoder (
        .PADDR      (PADDR),
        .PSEL       (PSEL),
        .PSEL_GPIO  (PSEL_GPIO),
        .PSEL_UART  (PSEL_UART),
        .PSEL_TIMER (PSEL_TIMER)
    );

    // ------------------------------------------------------------
    // Mux tra du lieu ve master (PRDATA / PREADY / PSLVERR)
    // Khong slave nao duoc chon -> PREADY=1 + PSLVERR=1 de CPU khong bi treo.
    // ------------------------------------------------------------
    always_comb begin
        PRDATA  = 32'd0;
        PREADY  = 1'b1;
        PSLVERR = 1'b1;

        if (PSEL_GPIO) begin
            PRDATA  = gpio_prdata;
            PREADY  = gpio_pready;
            PSLVERR = gpio_pslverr;
        end
        else if (PSEL_UART) begin
            PRDATA  = uart_prdata;
            PREADY  = uart_pready;
            PSLVERR = uart_pslverr;
        end
        else if (PSEL_TIMER) begin
            PRDATA  = timer_prdata;
            PREADY  = timer_pready;
            PSLVERR = timer_pslverr;
        end
    end

    // ------------------------------------------------------------
    // Peripherals
    // ------------------------------------------------------------
    apb_gpio u_gpio (
        .PCLK    (clk),
        .PRESETn (~reset),
        .PADDR   (PADDR),
        .PWDATA  (PWDATA),
        .PWRITE  (PWRITE),
        .PSEL    (PSEL_GPIO),
        .PENABLE (PENABLE),
        .PRDATA  (gpio_prdata),
        .PREADY  (gpio_pready),
        .PSLVERR (gpio_pslverr),
        .gpio_out(gpio_out),
        .gpio_dir(gpio_dir),
        .gpio_in (gpio_in)
    );

    apb_uart #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE),
        .WAIT_CYCLES (UART_WAIT_CYCLES)
    ) u_uart (
        .PCLK    (clk),
        .PRESETn (~reset),
        .PADDR   (PADDR),
        .PWDATA  (PWDATA),
        .PWRITE  (PWRITE),
        .PSEL    (PSEL_UART),
        .PENABLE (PENABLE),
        .PRDATA  (uart_prdata),
        .PREADY  (uart_pready),
        .PSLVERR (uart_pslverr),
        .uart_tx (uart_tx)
    );

    apb_timer u_timer (
        .PCLK    (clk),
        .PRESETn (~reset),
        .PADDR   (PADDR),
        .PWDATA  (PWDATA),
        .PWRITE  (PWRITE),
        .PSEL    (PSEL_TIMER),
        .PENABLE (PENABLE),
        .PRDATA  (timer_prdata),
        .PREADY  (timer_pready),
        .PSLVERR (timer_pslverr),
        .timer_irq(timer_irq)
    );

endmodule
