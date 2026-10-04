// orange = Register File + ALU.
// [SUA] data_mem da duoc chuyen ra soc_top (de chen duoc cau APB). orange chi lo
//       phan tinh toan va xuat cac tin hieu truy cap bo nho ra ngoai.
module orange #(
    parameter DATA_WIDTH = 32
) (
    input  logic [4:0] rs1,
    input  logic [4:0] rs2,
    input  logic [4:0] rd,
    input  logic [DATA_WIDTH-1:0] ImmExt,
    input  logic [DATA_WIDTH-1:0] PCPlus4,
    input  logic clk,
    input  logic AluSrc,
    input  logic [3:0] ALUControl,
    input  logic WE3,                         // RegWrite & ~stall (tinh o cpu_core)
    input  logic [1:0] ResultSrc,
    input  logic [4:0] testRegAddress,
    input  logic [DATA_WIDTH-1:0] ReadData,   // [THEM] du lieu doc ve tu RAM/APB
    output logic Zero,
    output logic [DATA_WIDTH-1:0] Result,
    output logic [DATA_WIDTH-1:0] ALUResult,
    output logic [DATA_WIDTH-1:0] WriteData   // [THEM] gia tri rs2 de ghi (store)
);
    logic [DATA_WIDTH-1:0] SrcA;
    logic [DATA_WIDTH-1:0] Reg_DATA_IN;

    always_comb begin
        case (ResultSrc)
            2'b00:   Reg_DATA_IN = ALUResult;
            2'b01:   Reg_DATA_IN = ReadData;
            2'b10:   Reg_DATA_IN = PCPlus4;
            default: Reg_DATA_IN = ALUResult;   // [THEM] tranh latch
        endcase
    end

    reg_file RegFile (
        .clk(clk), .AD1(rs1), .AD2(rs2), .AD3(rd), .WD3(Reg_DATA_IN), .WE3(WE3),
        .testRegAddress(testRegAddress),
        .RD1(SrcA), .RD2(WriteData), .testRegData(Result)
    );

    alu ALU (
        .ALUControl(ALUControl),
        .SrcA(SrcA),
        .SrcB(AluSrc ? ImmExt : WriteData),
        .Zero(Zero),
        .ALUResult(ALUResult)
    );
endmodule
