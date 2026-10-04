// cpu_core = "master" cua core goc (RV32I don chu ky), da sua de:
//   (1) nhan tin hieu stall tu cau APB,
//   (2) xuat giao dien bo nho du lieu ra ngoai (soc_top quyet dinh RAM hay APB).
// Doi ten de khong nham voi apb_master.
module cpu_core #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 32,
    parameter INSTR_FILE = "instr.mem"
)(
    input  logic clk,
    input  logic rst,                              // tich cuc muc cao (nhu core goc)
    input  logic stall,                            // [THEM] 1 = dung CPU
    input  logic [4:0] testRegAddress,             // cong debug (giu tu core goc)
    output logic [DATA_WIDTH-1:0] Result,          // gia tri thanh ghi testRegAddress
    // giao dien bo nho du lieu [THEM]
    output logic [DATA_WIDTH-1:0] dmem_addr,
    output logic [DATA_WIDTH-1:0] dmem_wdata,
    output logic dmem_we,
    output logic dmem_re,
    output logic [2:0] dmem_ctrl,                  // funct3: kich thuoc b/h/w
    input  logic [DATA_WIDTH-1:0] dmem_rdata,
    output logic [ADDR_WIDTH-1:0] pc_out           // de xem tren waveform
);
    // ---------- PC ----------
    logic [DATA_WIDTH-1:0] Instr;
    logic [ADDR_WIDTH-1:0] PC;
    logic [DATA_WIDTH-1:0] PCPlus4;
    // ---------- control ----------
    logic [1:0] PCSrc, ResultSrc;
    logic       MemWrite, ALUSrc, RegWrite;
    logic [3:0] ALUControl;
    logic [2:0] AddressingControl;
    // ---------- ALU ----------
    logic [DATA_WIDTH-1:0] ImmExt, ALUResult, WriteData;
    logic Zero;

    P_C u_pc (
        .clk(clk), .rst(rst), .stall(stall),
        .PCsrc(PCSrc), .ImmEXT(ImmExt), .ALUResult(ALUResult),
        .PC(PC), .PCPlus4(PCPlus4)
    );

    green #(.INSTR_FILE(INSTR_FILE)) u_green (
        .A(PC), .Zero(Zero),
        .MemWrite(MemWrite), .RegWrite(RegWrite), .ALUControl(ALUControl),
        .ALUSrc(ALUSrc), .PCSrc(PCSrc), .ResultSrc(ResultSrc),
        .ImmExt(ImmExt), .Instr(Instr), .AddressingControl(AddressingControl)
    );

    orange u_orange (
        .rs1(Instr[19:15]), .rs2(Instr[24:20]), .rd(Instr[11:7]),
        .ImmExt(ImmExt), .PCPlus4(PCPlus4), .clk(clk),
        .AluSrc(ALUSrc), .ALUControl(ALUControl),
        .WE3(RegWrite & ~stall),                   // [THEM] chan ghi thanh ghi khi stall
        .ResultSrc(ResultSrc), .testRegAddress(testRegAddress),
        .ReadData(dmem_rdata),
        .Zero(Zero), .Result(Result), .ALUResult(ALUResult), .WriteData(WriteData)
    );

    // giao dien bo nho du lieu
    assign dmem_addr  = ALUResult;
    assign dmem_wdata = WriteData;
    assign dmem_we    = MemWrite;
    assign dmem_re    = (ResultSrc == 2'b01);      // chi lenh load moi chon ResultSrc = 01
    assign dmem_ctrl  = AddressingControl;
    assign pc_out     = PC;
endmodule
