// Timer: +0x0 COUNT (R/W), +0x4 COMPARE (R/W), +0x8 CTRL (bit0 = enable)
module apb_timer (
    input  wire        PCLK, PRESETn,
    input  wire        PSEL, PENABLE, PWRITE,
    input  wire [7:0]  PADDR,
    input  wire [31:0] PWDATA,
    output reg  [31:0] PRDATA,
    output wire        PREADY,
    output wire        irq
);
    reg [31:0] count, cmp;
    reg        en;
    wire wr = PSEL & PENABLE & PWRITE;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            count <= 32'd0; cmp <= {32{1'b1}}; en <= 1'b0;
        end else begin
            if (en) count <= count + 32'd1;
            if (wr) begin
                case (PADDR[3:0])
                    4'h0: count <= PWDATA;
                    4'h4: cmp   <= PWDATA;
                    4'h8: en    <= PWDATA[0];
                    default: ;
                endcase
            end
        end
    end

    always @* begin
        case (PADDR[3:0])
            4'h0:    PRDATA = count;
            4'h4:    PRDATA = cmp;
            4'h8:    PRDATA = {31'd0, en};
            default: PRDATA = 32'd0;
        endcase
    end

    assign irq    = (count == cmp) & en;
    assign PREADY = 1'b1;
endmodule
