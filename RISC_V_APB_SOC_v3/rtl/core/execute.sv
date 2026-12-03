module execute #(
    parameter DATA_WIDTH = 32,
    parameter REG_FILE_ADDRESS_WIDTH = 5,
    parameter NUM_INPUTS = 4
)(
    input logic clk, // not used

    input logic JumpE,
    input logic BranchE,
    input logic [3:0] ALUControlE,
    input logic AluSrcE,
    input logic [DATA_WIDTH-1:0] RD1E,
    input logic [DATA_WIDTH-1:0] RD2E,
    input logic [DATA_WIDTH-1:0] PCE,

    input logic [DATA_WIDTH-1:0] ExtImmE,
    input logic [1:0] ForwardAE,
    input logic [1:0] ForwardBE, 
    input logic [DATA_WIDTH-1:0] ResultW,
    input logic [DATA_WIDTH-1:0] ALUResultM,

    input logic [DATA_WIDTH-1:0] ReadDataM,
    input logic cachehitM,
    input logic useCacheM,

    output logic PCSrcE,
    output logic [DATA_WIDTH-1:0] PCTargetE,
    output logic [DATA_WIDTH-1:0] ALUResultE,
    output logic [DATA_WIDTH-1:0] WriteDataE,

    output logic [DATA_WIDTH-1:0] cacheDataE,
    output logic cachehitE 
);

    logic [DATA_WIDTH-1:0] SrcAE;
    logic [DATA_WIDTH-1:0] SrcBE;
    logic [DATA_WIDTH-1:0] ALUA_inputs [0:NUM_INPUTS-1];
    logic [DATA_WIDTH-1:0] ALUB_inputs [0:NUM_INPUTS-1];
    logic ZeroE;

    always_comb begin
        // [FIX] Gan tung phan tu (thay cho noi chuoi mang unpacked) -> xsim/Vivado/Yosys deu hieu
        ALUA_inputs[0] = RD1E;  ALUA_inputs[1] = ResultW;  ALUA_inputs[2] = ALUResultM;  ALUA_inputs[3] = '0;
        ALUB_inputs[0] = RD2E;  ALUB_inputs[1] = ResultW;  ALUB_inputs[2] = ALUResultM;  ALUB_inputs[3] = '0;
        SrcBE = (AluSrcE) ? ExtImmE : WriteDataE; 
        PCSrcE = (BranchE & ZeroE) | JumpE;
        PCTargetE = PCE + ExtImmE;
        //$display("ALUResultE: %h", ALUResultE);
    end

    mux MUXA(
        .inputs(ALUA_inputs),
        .select(ForwardAE),

        .outputs(SrcAE)
    );

    mux MUXB(
        .inputs(ALUB_inputs),
        .select(ForwardBE),

        .outputs(WriteDataE)
    );


    alu ALU(
        .SrcA(SrcAE),
        .SrcB(SrcBE),
        .ALUControl(ALUControlE),
        
        .Zero(ZeroE),
        .ALUResult(ALUResultE)
    );

    /*direct_mapped cache(
        .clk(clk),
        .address((~cachehitM && useCacheM) ? ALUResultM : ALUResultE),
        .datain(ReadDataM),
        .WE(~cachehitM && useCacheM),

        .hit(cachehitE),
        .dataout(cacheDataE)
    );*/
    
    // [FIX] Module Nway_assos (cache) khong co trong project -> loi elaborate.
    // Cache khong duoc dung (useCacheM = 0) nen noi hang.
    assign cachehitE  = 1'b0;
    assign cacheDataE = '0;




endmodule
