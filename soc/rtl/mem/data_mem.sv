// Bo nho du lieu 128 KB (0x0000_0000 - 0x0001_FFFF), ghi dong bo, doc to hop.
// Ho tro lb/lh/lw/lbu/lhu va sb/sh/sw nhu core goc.
module data_mem #(
    parameter DATA_WIDTH    = 32,
    parameter STORAGE_WIDTH = 8,
    parameter INIT_FILE     = "",           // de trong = khong nap du lieu
    parameter INIT_BASE     = 17'h10000     // dia chi bat dau nap (giong core goc)
)(
    input  logic [DATA_WIDTH-1:0] A,
    input  logic clk,
    input  logic WE,
    input  logic [2:0] AddressingControl,
    input  logic [DATA_WIDTH-1:0] WD,
    output logic [DATA_WIDTH-1:0] RD
);
    // [SUA] core goc dung "logic x = A[..]" -> chi gan MOT LAN luc t=0, khong theo A.
    //       Doi sang wire de luon theo gia tri hien tai.
    wire [1:0]  addressing_mode = AddressingControl[1:0];
    wire        zero_extend     = AddressingControl[2];
    wire [16:0] addr            = A[16:0];

    logic [STORAGE_WIDTH-1:0] ram_array [0:2**17-1];

    integer k;
    initial begin
        for (k = 0; k < 2**17; k = k + 1) ram_array[k] = 8'h00;
        if (INIT_FILE != "") $readmemh(INIT_FILE, ram_array, INIT_BASE);
    end

    // ghi (store)
    always_ff @(posedge clk) begin
        if (WE) begin
            case (addressing_mode)
                2'b00: ram_array[addr] <= WD[7:0];
                2'b01: begin
                    ram_array[addr]          <= WD[7:0];
                    ram_array[addr+17'd1]    <= WD[15:8];
                end
                2'b10: begin
                    ram_array[addr]          <= WD[7:0];
                    ram_array[addr+17'd1]    <= WD[15:8];
                    ram_array[addr+17'd2]    <= WD[23:16];
                    ram_array[addr+17'd3]    <= WD[31:24];
                end
                default: ;
            endcase
        end
    end

    // doc (load) - little-endian
    wire [7:0] b0 = ram_array[addr];
    wire [7:0] b1 = ram_array[addr+17'd1];
    wire [7:0] b2 = ram_array[addr+17'd2];
    wire [7:0] b3 = ram_array[addr+17'd3];

    always_comb begin
        case (addressing_mode)
            2'b00:   RD = zero_extend ? {24'b0, b0} : {{24{b0[7]}}, b0};            // lbu / lb
            2'b01:   RD = zero_extend ? {16'b0, b1, b0} : {{16{b1[7]}}, b1, b0};    // lhu / lh
            2'b10:   RD = {b3, b2, b1, b0};                                         // lw
            default: RD = 32'd0;
        endcase
    end
endmodule
