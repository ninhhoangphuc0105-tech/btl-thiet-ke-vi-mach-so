// GPIO: +0x0 DATA_OUT (R/W), +0x4 DATA_IN (R)
module apb_gpio (
    input  wire        PCLK, PRESETn,
    input  wire        PSEL, PENABLE, PWRITE,
    input  wire [7:0]  PADDR,
    input  wire [31:0] PWDATA,
    output reg  [31:0] PRDATA,
    output wire        PREADY,
    input  wire [31:0] gpio_in,
    output wire [31:0] gpio_out
);
    reg [31:0] dout;
    wire wr = PSEL & PENABLE & PWRITE;

    always @(posedge PCLK or negedge PRESETn)
        if (!PRESETn)                      dout <= 32'd0;
        else if (wr && PADDR[3:0] == 4'h0) dout <= PWDATA;

    always @* begin
        case (PADDR[3:0])
            4'h0:    PRDATA = dout;
            4'h4:    PRDATA = gpio_in;
            default: PRDATA = 32'd0;
        endcase
    end

    assign gpio_out = dout;
    assign PREADY   = 1'b1;
endmodule
