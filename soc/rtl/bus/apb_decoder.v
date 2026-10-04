// Giai ma PADDR[15:12]: 0 = GPIO, 1 = UART, 2 = TIMER.
// Dia chi khong co slave -> PREADY = 1 de CPU khong bi treo.
module apb_decoder (
    input  wire [31:0] PADDR,
    input  wire        PSEL,
    output wire        PSEL_GPIO, PSEL_UART, PSEL_TIMER,
    input  wire [31:0] PRDATA_GPIO, PRDATA_UART, PRDATA_TIMER,
    input  wire        PREADY_GPIO, PREADY_UART, PREADY_TIMER,
    output reg  [31:0] PRDATA,
    output reg         PREADY
);
    wire sel_gpio  = (PADDR[15:12] == 4'h0);
    wire sel_uart  = (PADDR[15:12] == 4'h1);
    wire sel_timer = (PADDR[15:12] == 4'h2);

    assign PSEL_GPIO  = PSEL & sel_gpio;
    assign PSEL_UART  = PSEL & sel_uart;
    assign PSEL_TIMER = PSEL & sel_timer;

    always @* begin
        PRDATA = 32'd0;
        PREADY = 1'b1;
        if (sel_gpio) begin
            PRDATA = PRDATA_GPIO;  PREADY = PREADY_GPIO;
        end else if (sel_uart) begin
            PRDATA = PRDATA_UART;  PREADY = PREADY_UART;
        end else if (sel_timer) begin
            PRDATA = PRDATA_TIMER; PREADY = PREADY_TIMER;
        end
    end
endmodule
