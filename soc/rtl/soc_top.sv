// SoC RISC-V RV32I don chu ky + stall + APB (GPIO, UART, Timer)
//
// Ban do dia chi du lieu:
//   0x0000_0000 - 0x0001_FFFF : RAM du lieu (data_mem, truy cap truc tiep, 1 chu ky)
//   0x4000_0000 : GPIO    (+0 DATA_OUT, +4 DATA_IN)
//   0x4000_1000 : UART    (+0 TXDATA,   +4 STATUS[0]=busy)
//   0x4000_2000 : TIMER   (+0 COUNT, +4 COMPARE, +8 CTRL[0]=enable)
// Bo nho lenh: PC reset = 0xBFC0_0000 (nhu core goc), inst_mem 4 KB.
module soc_top #(
    parameter INSTR_FILE = "instr.mem",
    parameter DATA_FILE  = "",
    parameter UART_DIV   = 434               // clk / baud
)(
    input  logic        clk,
    input  logic        rst,                 // tich cuc muc cao
    input  logic [31:0] gpio_in,
    output logic [31:0] gpio_out,
    output logic        uart_tx,
    output logic        timer_irq,
    // debug (giu tu core goc)
    input  logic [4:0]  testRegAddress,
    output logic [31:0] Result
);
    wire rst_n = ~rst;                       // APB dung reset tich cuc muc thap

    // CPU <-> bo nho du lieu
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata, ram_rdata, apb_rdata, pc_out;
    logic [2:0]  dmem_ctrl;
    logic        dmem_we, dmem_re, stall;

    wire is_apb  = (dmem_addr[31:16] == 16'h4000);
    wire apb_req = (dmem_we | dmem_re) & is_apb;

    assign dmem_rdata = is_apb ? apb_rdata : ram_rdata;

    cpu_core #(.INSTR_FILE(INSTR_FILE)) u_cpu (
        .clk(clk), .rst(rst), .stall(stall),
        .testRegAddress(testRegAddress), .Result(Result),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata),
        .dmem_we(dmem_we), .dmem_re(dmem_re), .dmem_ctrl(dmem_ctrl),
        .dmem_rdata(dmem_rdata), .pc_out(pc_out)
    );

    data_mem #(.INIT_FILE(DATA_FILE)) u_ram (
        .A(dmem_addr), .clk(clk),
        .WE(dmem_we & ~is_apb & ~stall),     // khong ghi RAM khi truy cap APB / dang stall
        .AddressingControl(dmem_ctrl), .WD(dmem_wdata), .RD(ram_rdata)
    );

    // ---------------- APB ----------------
    wire [31:0] PADDR, PWDATA, PRDATA;
    wire        PSEL, PENABLE, PWRITE, PREADY;
    wire        PSEL_GPIO, PSEL_UART, PSEL_TIMER;
    wire [31:0] PRD_GPIO, PRD_UART, PRD_TIMER;
    wire        PRDY_GPIO, PRDY_UART, PRDY_TIMER;

    apb_master u_apbm (
        .clk(clk), .rst_n(rst_n),
        .req(apb_req), .we(dmem_we), .addr(dmem_addr), .wdata(dmem_wdata),
        .rdata(apb_rdata), .stall(stall),
        .PADDR(PADDR), .PWDATA(PWDATA), .PSEL(PSEL), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PRDATA(PRDATA), .PREADY(PREADY)
    );

    apb_decoder u_dec (
        .PADDR(PADDR), .PSEL(PSEL),
        .PSEL_GPIO(PSEL_GPIO), .PSEL_UART(PSEL_UART), .PSEL_TIMER(PSEL_TIMER),
        .PRDATA_GPIO(PRD_GPIO), .PRDATA_UART(PRD_UART), .PRDATA_TIMER(PRD_TIMER),
        .PREADY_GPIO(PRDY_GPIO), .PREADY_UART(PRDY_UART), .PREADY_TIMER(PRDY_TIMER),
        .PRDATA(PRDATA), .PREADY(PREADY)
    );

    apb_gpio u_gpio (
        .PCLK(clk), .PRESETn(rst_n), .PSEL(PSEL_GPIO), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR[7:0]), .PWDATA(PWDATA),
        .PRDATA(PRD_GPIO), .PREADY(PRDY_GPIO),
        .gpio_in(gpio_in), .gpio_out(gpio_out)
    );

    apb_uart #(.CLKS_PER_BIT(UART_DIV)) u_uart (
        .PCLK(clk), .PRESETn(rst_n), .PSEL(PSEL_UART), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR[7:0]), .PWDATA(PWDATA),
        .PRDATA(PRD_UART), .PREADY(PRDY_UART), .txd(uart_tx)
    );

    apb_timer u_timer (
        .PCLK(clk), .PRESETn(rst_n), .PSEL(PSEL_TIMER), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR[7:0]), .PWDATA(PWDATA),
        .PRDATA(PRD_TIMER), .PREADY(PRDY_TIMER), .irq(timer_irq)
    );
endmodule
