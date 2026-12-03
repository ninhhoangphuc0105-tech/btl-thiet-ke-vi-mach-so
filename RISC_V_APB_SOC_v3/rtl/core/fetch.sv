module fetch #(
    parameter DATA_WIDTH = 32
)(
    input  logic clk,
    input  logic reset,
    input  logic enable,
    input  logic PCSrcE,
    input  logic JALRinstrE,
    input  logic [DATA_WIDTH-1:0] ALUResultE,
    input  logic [DATA_WIDTH-1:0] PCTargetE,
    
    // Nhận mã lệnh đọc về từ instr_rom.sv (ở ngoài riscv_core)
    input  logic [DATA_WIDTH-1:0] imem_rdata, 
    
    // Xuất mã lệnh sang thanh ghi decode_pipeline (IF/ID)
    output logic [DATA_WIDTH-1:0] instrF,
    output logic [DATA_WIDTH-1:0] PCPlus4F,
    
    // Xuất địa chỉ PC ra ngoài để nối vào cổng địa chỉ của instr_rom.sv
    output logic [DATA_WIDTH-1:0] PCF
);

    PC counter(
        .clk(clk),
        .reset(reset),
        .enable(enable),
        .ALUResultE(ALUResultE),
        .PCTargetE(PCTargetE),
        .PCSrcE(PCSrcE),
        .JALRinstr(JALRinstrE),
        .PCPlus4F(PCPlus4F),
        .PCF(PCF)
    );

    // Nối thẳng dữ liệu từ instr_rom vào đường instrF của tầng Fetch
    assign instrF = imem_rdata;

endmodule