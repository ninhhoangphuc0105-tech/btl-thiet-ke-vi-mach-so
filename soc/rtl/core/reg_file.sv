module reg_file #(
    parameter DATA_WIDTH = 32,
    parameter ADDRESS_WIDTH = 5
)(
    input  logic clk,
    input  logic [ADDRESS_WIDTH-1:0] AD1,   // source reg1 address
    input  logic [ADDRESS_WIDTH-1:0] AD2,   // source reg2 address
    input  logic [ADDRESS_WIDTH-1:0] AD3,   // dest reg address
    input  logic WE3,                       // write enable (da bao gom ~stall o cpu_core)
    input  logic [DATA_WIDTH-1:0] WD3,      // data to write
    input  logic [ADDRESS_WIDTH-1:0] testRegAddress,
    output logic [DATA_WIDTH-1:0] RD1,
    output logic [DATA_WIDTH-1:0] RD2,
    output logic [DATA_WIDTH-1:0] testRegData
);
    logic [DATA_WIDTH-1:0] register_file [2**ADDRESS_WIDTH-1:0];

    // [SUA] xoa regfile luc dau: tranh gia tri 'x' (x0 ban dau chua tung duoc ghi)
    integer i;
    initial for (i = 0; i < 2**ADDRESS_WIDTH; i = i + 1) register_file[i] = '0;

    always_ff @(posedge clk)
        if (WE3 && AD3 != 5'd0) register_file[AD3] <= WD3;

    // [SUA] x0 luon doc ra 0
    assign RD1         = (AD1 == 5'd0)            ? '0 : register_file[AD1];
    assign RD2         = (AD2 == 5'd0)            ? '0 : register_file[AD2];
    assign testRegData = (testRegAddress == 5'd0) ? '0 : register_file[testRegAddress];
endmodule
