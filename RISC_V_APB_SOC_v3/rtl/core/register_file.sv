module register_file #(
    parameter DATA_WIDTH = 32,
    parameter ADDRESS_WIDTH = 5
)(
    input  logic                              clk,
    input  logic [ADDRESS_WIDTH-1:0]          A1,
    input  logic [ADDRESS_WIDTH-1:0]          A2,
    input  logic [ADDRESS_WIDTH-1:0]          A3,
    input  logic [DATA_WIDTH-1:0]             WD3,
    input  logic                              WE3, 
    input  logic [ADDRESS_WIDTH-1:0] testRegAddress,

    output logic [DATA_WIDTH-1:0]             testRegData,
    output logic [DATA_WIDTH-1:0]             RD1,
    output logic [DATA_WIDTH-1:0]             RD2
);

logic [DATA_WIDTH-1:0] reg_file [2**ADDRESS_WIDTH-1:0];

// [FIX] Khoi tao toan bo thanh ghi = 0. Truoc day khong khoi tao -> xsim cho X,
// va x0 doc ra X (addi x1,x0,imm / bne x8,x0 se bi X lan het he thong).
initial begin
    for (int i = 0; i < 2**ADDRESS_WIDTH; i++) reg_file[i] = '0;
end

always_ff @(negedge clk) begin
    if(WE3) 
        reg_file[A3] <= (A3 == 5'd0) ? 32'd0 : WD3;
end 

always_comb begin
    RD1 = (A1 == '0) ? '0 : reg_file[A1];   // [FIX] x0 luon bang 0
    RD2 = (A2 == '0) ? '0 : reg_file[A2];
    testRegData = (testRegAddress == '0) ? '0 : reg_file[testRegAddress];

end

endmodule
