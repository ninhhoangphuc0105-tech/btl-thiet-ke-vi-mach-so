// UART TX 8N1: +0x0 TXDATA (W), +0x4 STATUS (R, bit0 = busy)
// Ghi TXDATA khi dang ban -> PREADY = 0 (wait state) -> CPU bi stall den khi UART ranh.
module apb_uart #(parameter CLKS_PER_BIT = 434) (   // 50 MHz / 115200
    input  wire        PCLK, PRESETn,
    input  wire        PSEL, PENABLE, PWRITE,
    input  wire [7:0]  PADDR,
    input  wire [31:0] PWDATA,
    output wire [31:0] PRDATA,
    output wire        PREADY,
    output reg         txd
);
    reg [9:0]  shifter;
    reg [3:0]  bit_cnt;
    reg [15:0] baud_cnt;
    reg        busy;

    wire sel_tx = PSEL & PENABLE & PWRITE & (PADDR[3:0] == 4'h0);
    wire wr_tx  = sel_tx & ~busy;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            busy <= 1'b0; txd <= 1'b1; bit_cnt <= 4'd0;
            baud_cnt <= 16'd0; shifter <= 10'h3FF;
        end else if (wr_tx) begin
            shifter  <= {1'b1, PWDATA[7:0], 1'b0};   // stop, data, start
            busy     <= 1'b1;
            bit_cnt  <= 4'd0;
            baud_cnt <= 16'd0;
        end else if (busy) begin
            if (baud_cnt == CLKS_PER_BIT - 1) begin
                baud_cnt <= 16'd0;
                txd      <= shifter[0];
                shifter  <= {1'b1, shifter[9:1]};
                if (bit_cnt == 4'd9) busy <= 1'b0;
                else                 bit_cnt <= bit_cnt + 4'd1;
            end else
                baud_cnt <= baud_cnt + 16'd1;
        end
    end

    assign PRDATA = (PADDR[3:0] == 4'h4) ? {31'd0, busy} : 32'd0;
    assign PREADY = ~(sel_tx & busy);
endmodule
