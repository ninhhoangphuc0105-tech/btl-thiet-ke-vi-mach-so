// Cau noi CPU -> APB. FSM 3 trang thai IDLE -> SETUP -> ACCESS.
// stall = 1 tu luc CPU yeu cau cho den het chu ky ACCESS co PREADY = 1.
module apb_master (
    input  wire        clk, rst_n,
    // phia CPU
    input  wire        req, we,
    input  wire [31:0] addr, wdata,
    output wire [31:0] rdata,
    output wire        stall,
    // phia APB
    output reg  [31:0] PADDR, PWDATA,
    output wire        PSEL, PENABLE,
    output reg         PWRITE,
    input  wire [31:0] PRDATA,
    input  wire        PREADY
);
    localparam IDLE = 2'd0, SETUP = 2'd1, ACCESS = 2'd2;
    reg [1:0] state, next;

    always @(posedge clk or negedge rst_n)
        if (!rst_n) state <= IDLE;
        else        state <= next;

    always @* begin
        next = state;
        case (state)
            IDLE:    if (req)    next = SETUP;
            SETUP:               next = ACCESS;
            ACCESS:  if (PREADY) next = IDLE;
            default:             next = IDLE;
        endcase
    end

    // chot dia chi/du lieu luc bat dau giao dich de chung on dinh suot SETUP..ACCESS
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            PADDR <= 32'd0; PWDATA <= 32'd0; PWRITE <= 1'b0;
        end else if (state == IDLE && req) begin
            PADDR <= addr; PWDATA <= wdata; PWRITE <= we;
        end

    assign PSEL    = (state != IDLE);
    assign PENABLE = (state == ACCESS);

    wire done = (state == ACCESS) && PREADY;
    assign rdata = PRDATA;
    assign stall = req && !done;
endmodule
