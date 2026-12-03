module riscv_core (

    // =====================================================
    // CLOCK / RESET
    // =====================================================

    input  logic        clk,
    input  logic        reset,


    // =====================================================
    // INSTRUCTION MEMORY INTERFACE
    // =====================================================

    output logic [31:0] instr_addr,
    input  logic [31:0] instruction,


    // =====================================================
    // DATA MEMORY INTERFACE
    // =====================================================

    output logic        mem_valid,
    output logic        mem_write,

    output logic [31:0] mem_addr,
    output logic [31:0] mem_wdata,

    input  logic [31:0] mem_rdata,
    input  logic        mem_ready,


    // =====================================================
    // DEBUG SIGNALS
    // =====================================================

    output logic [31:0] debug_pc,
    output logic [31:0] debug_alu_result,
    output logic        debug_stall

);

    // Thông s? d? r?ng d? li?u và d?a ch? thanh ghi
    parameter DATA_WIDTH = 32;
    parameter REG_FILE_ADDRESS_WIDTH = 5;

    // =====================================================
    // KHAI BÁO CÁC DÂY TÍN HI?U N?I B? (INTERNAL WIRES)
    // =====================================================

    // Tín hi?u di?u khi?n t? Hazard Unit
    logic [1:0]            ForwardAE;
    logic [1:0]            ForwardBE;
    logic                  StallFetch;
    logic                  StallDecode;
    logic                  StallExecute;
    logic                  StallMemory;
    logic                  StallWriteback;
    logic                  FlushDecode;
    logic                  FlushExecute;
    logic                  FlushWriteback;

    // Tín hi?u t?ng Fetch (IF)
    logic [DATA_WIDTH-1:0] instrF;
    logic [DATA_WIDTH-1:0] PCPlus4F;
    logic [DATA_WIDTH-1:0] PCF;

    // Tín hi?u t?ng Decode (ID)
    logic [DATA_WIDTH-1:0] instrD;
    logic [DATA_WIDTH-1:0] PCD;
    logic [DATA_WIDTH-1:0] PCPlus4D;
    logic                  RegWriteD;
    logic [1:0]            ResultSrcD;
    logic                  MemWriteD;
    logic                  JumpD;
    logic                  BranchD;
    logic [3:0]            ALUControlD;
    logic                  ALUSrcD;
    logic [DATA_WIDTH-1:0] RD1D;
    logic [DATA_WIDTH-1:0] RD2D;
    logic [4:0]            Rs1D;
    logic [4:0]            Rs2D;
    logic [4:0]            RdD;
    logic [DATA_WIDTH-1:0] ExtImmD;
    logic                  JALRInstrD;
    logic [2:0]            AddressingControlD;
    logic [31:0]           testRegData_dummy;

    // Tín hi?u t?ng Execute (EX)
    logic                  RegWriteE;
    logic [1:0]            ResultSrcE;
    logic                  MemWriteE;
    logic                  JumpE;
    logic                  BranchE;
    logic [3:0]            ALUControlE;
    logic                  ALUSrcE;
    logic [DATA_WIDTH-1:0] RD1E;
    logic [DATA_WIDTH-1:0] RD2E;
    logic [DATA_WIDTH-1:0] PCE;
    logic [4:0]            Rs1E;
    logic [4:0]            Rs2E;
    logic [4:0]            RdE;
    logic [DATA_WIDTH-1:0] ExtImmE;
    logic [DATA_WIDTH-1:0] PCPlus4E;
    logic                  JALRInstrE;
    logic [2:0]            AddressingControlE;
    logic                  PCSrcE;
    logic [DATA_WIDTH-1:0] ALUResultE;
    logic [DATA_WIDTH-1:0] PCTargetE;
    logic [DATA_WIDTH-1:0] WriteDataE;
    logic [DATA_WIDTH-1:0] cacheDataE;
    logic                  cachehitE;

    // Tín hi?u t?ng Memory (MEM)
    logic                              RegWriteM;
    logic [1:0]                        ResultSrcM;
    logic [DATA_WIDTH-1:0]             ALUResultM;
    logic [DATA_WIDTH-1:0]             WriteDataM;
    logic                              MemWriteM;
    logic [REG_FILE_ADDRESS_WIDTH-1:0] RdM;
    logic [2:0]                        AddressingControlM;
    logic [DATA_WIDTH-1:0]             PCPlus4M;
    logic [DATA_WIDTH-1:0]             cacheDataM;
    logic                              cachehitM;
    logic [DATA_WIDTH-1:0]             ReadDataM;
    logic                              MemReadM;
    logic                              dmem_re;
    logic                              useCacheM;

    // Tín hi?u t?ng Writeback (WB)
    logic [1:0]            ResultSrcW;
    logic [DATA_WIDTH-1:0] ALUResultW;
    logic [DATA_WIDTH-1:0] ReadDataW;
    logic [4:0]            RdW;
    logic                  RegWriteW;
    logic [DATA_WIDTH-1:0] PCPlus4W;
    logic [DATA_WIDTH-1:0] ResultW;

    // =====================================================
    // LOGIC BÁO B?N APB & TÍN HI?U DEBUG
    // =====================================================

    // Khi mem_valid dang b?t mà mem_ready chua lên 1 -> H? th?ng b?n ch? APB
    logic apb_busy;
    assign apb_busy         = mem_valid & ~mem_ready;
    assign debug_stall      = apb_busy | StallFetch;
    assign debug_pc         = PCF;
    assign debug_alu_result = ALUResultE;


    // =====================================================
    // 1. FETCH STAGE (IF)
    // =====================================================

    assign instr_addr = PCF; // N?i PC ra b? nh? l?nh (instr_rom)

    fetch fetch(
        .clk        (clk),
        .reset      (reset),
        .enable     (~StallFetch),
        .PCSrcE     (PCSrcE),
        .JALRinstrE (JALRInstrE),
        .ALUResultE (ALUResultE),
        .PCTargetE  (PCTargetE),
        .imem_rdata (instruction),
        .instrF     (instrF),
        .PCPlus4F   (PCPlus4F),
        .PCF        (PCF)
    );


    // =====================================================
    // 2. IF/ID PIPELINE REGISTER
    // =====================================================

    decode_pipeline decode_pipeline(
        .clk      (clk),
        .reset    (reset),
        .stall    (StallDecode),
        .flush    (FlushDecode),
        .instrF   (instrF),
        .PCF      (PCF),
        .PCPlus4F (PCPlus4F),
        .instrD   (instrD),
        .PCD      (PCD),
        .PCPlus4D (PCPlus4D)
    );


    // =====================================================
    // 3. DECODE STAGE (ID)
    // =====================================================

    decode decode(
        .clk                (clk),
        .instrD             (instrD),
        .ResultW            (ResultW),
        .RdW                (RdW),
        .RegWriteW          (RegWriteW),
        .testRegAddress     (5'b0),
        .testRegData        (testRegData_dummy),
        .RegWriteD          (RegWriteD),
        .ResultSrcD         (ResultSrcD),
        .MemWriteD          (MemWriteD),
        .JumpD              (JumpD),
        .BranchD            (BranchD),
        .ALUControlD        (ALUControlD),
        .ALUSrcD            (ALUSrcD),
        .JALRInstrD         (JALRInstrD),
        .AddressingControlD (AddressingControlD),
        .RD1D               (RD1D),
        .RD2D               (RD2D),
        .ExtImmD            (ExtImmD),
        .Rs1D               (Rs1D),
        .Rs2D               (Rs2D),
        .RdD                (RdD)
    );


    // =====================================================
    // 4. ID/EX PIPELINE REGISTER
    // =====================================================

    execute_pipeline execute_pipeline(
        .clk                (clk),
        .reset              (reset),
        .stall              (StallExecute),
        .flush              (FlushExecute),
        .PCD                (PCD),
        .PCPlus4D           (PCPlus4D),
        .RegWriteD          (RegWriteD),
        .ResultSrcD         (ResultSrcD),
        .MemWriteD          (MemWriteD),
        .JumpD              (JumpD),
        .BranchD            (BranchD),
        .ALUControlD        (ALUControlD),
        .ALUSrcD            (ALUSrcD),
        .RD1D               (RD1D),
        .RD2D               (RD2D),
        .Rs1D               (Rs1D),
        .Rs2D               (Rs2D),
        .RdD                (RdD),
        .ExtImmD            (ExtImmD),
        .JALRInstrD         (JALRInstrD),
        .AddressingControlD (AddressingControlD),
        .RegWriteE          (RegWriteE),
        .ResultSrcE         (ResultSrcE),
        .MemWriteE          (MemWriteE),
        .JumpE              (JumpE),
        .BranchE            (BranchE),
        .ALUControlE        (ALUControlE),
        .ALUSrcE            (ALUSrcE),
        .RD1E               (RD1E),
        .RD2E               (RD2E),
        .PCE                (PCE),
        .Rs1E               (Rs1E),
        .Rs2E               (Rs2E),
        .RdE                (RdE),
        .ExtImmE            (ExtImmE),
        .PCPlus4E           (PCPlus4E),
        .JALRInstrE         (JALRInstrE),
        .AddressingControlE (AddressingControlE)
    );


    // =====================================================
    // 5. EXECUTE STAGE (EX)
    // =====================================================

    execute execute(
        .clk        (clk),
        .JumpE      (JumpE),
        .BranchE    (BranchE),
        .ALUControlE(ALUControlE),
        .AluSrcE    (ALUSrcE),
        .RD1E       (RD1E),
        .RD2E       (RD2E),
        .PCE        (PCE),
        .ExtImmE    (ExtImmE),
        .ReadDataM  (ReadDataM),
        .cachehitM  (1'b0),
        .useCacheM  (1'b0),
        .ForwardAE  (ForwardAE),
        .ForwardBE  (ForwardBE),
        .ResultW    (ResultW),
        .ALUResultM (ALUResultM),
        .PCSrcE     (PCSrcE),
        .PCTargetE  (PCTargetE),
        .ALUResultE (ALUResultE),
        .WriteDataE (WriteDataE),
        .cacheDataE (cacheDataE),
        .cachehitE  (cachehitE)
    );


    // =====================================================
    // 6. EX/MEM PIPELINE REGISTER
    // =====================================================

    memory_pipeline memory_pipeline(
        .clk                (clk),
        .reset              (reset),
        .stall              (StallMemory),
        .RegWriteE          (RegWriteE),
        .ResultSrcE         (ResultSrcE),
        .MemWriteE          (MemWriteE),
        .ALUResultE         (ALUResultE),
        .WriteDataE         (WriteDataE),
        .RdE                (RdE),
        .PCPlus4E           (PCPlus4E),
        .AddressingControlE (AddressingControlE),
        .cacheDataE         (cacheDataE),
        .cachehitE          (cachehitE),
        .RegWriteM          (RegWriteM),
        .ResultSrcM         (ResultSrcM),
        .MemWriteM          (MemWriteM),
        .ALUResultM         (ALUResultM),
        .WriteDataM         (WriteDataM),
        .RdM                (RdM),
        .PCPlus4M           (PCPlus4M),
        .AddressingControlM (AddressingControlM),
        .cacheDataM         (cacheDataM),
        .cachehitM          (cachehitM)
    );


    // =====================================================
    // 7. MEMORY STAGE (MEM) & APB INTERFACE
    // =====================================================

    // Xác d?nh l?nh hi?n t?i ? t?ng MEM có ph?i là l?nh Load hay không
    assign MemReadM = (ResultSrcM == 2'b01);

    memory memory_unit(
        .clk                (clk),
        .ALUResultM         (ALUResultM),
        .WriteDataM         (WriteDataM),
        .MemWriteM          (MemWriteM),
        .MemReadM           (MemReadM),
        .AddressingControlM (AddressingControlM),
        .dmem_addr          (mem_addr),
        .dmem_wdata         (mem_wdata),
        .dmem_we            (mem_write),
        .dmem_re            (dmem_re),
        .dmem_size          (),
        .dmem_rdata         (mem_rdata),
        .ReadDataM          (ReadDataM)
    );

    // B?t mem_valid kích ho?t APB Master khi có yêu c?u Ð?c (Load) HO?C Ghi (Store)
    assign mem_valid = dmem_re | mem_write;


    // =====================================================
    // 8. MEM/WB PIPELINE REGISTER
    // =====================================================

    assign useCacheM = 1'b0; // Không dùng data cache n?i b?, l?y tr?c ti?p ReadDataM t? APB

    writeback_pipeline writeback_pipeline(
        .clk        (clk),
        .reset      (reset),
        .stall      (StallWriteback),
        .flush      (FlushWriteback),
        .RegWriteM  (RegWriteM),
        .ResultSrcM (ResultSrcM),
        .ALUResultM (ALUResultM),
        .ReadDataM  (ReadDataM),
        .RdM        (RdM),
        .PCPlus4M   (PCPlus4M),
        .RegWriteW  (RegWriteW),
        .ResultSrcW (ResultSrcW),
        .ALUResultW (ALUResultW),
        .ReadDataW  (ReadDataW),
        .RdW        (RdW),
        .PCPlus4W   (PCPlus4W)
    );


    // =====================================================
    // 9. WRITEBACK STAGE (WB)
    // =====================================================

    writeback writeback(
        .ResultSrcW (ResultSrcW),
        .ALUResultW (ALUResultW),
        .ReadDataW  (ReadDataW),
        .PCPlus4W   (PCPlus4W),
        .ResultW    (ResultW)
    );


    // =====================================================
    // 10. HAZARD & APB STALL UNIT
    // =====================================================

    hazard_unit hazard_unit(
        .Rs1E           (Rs1E),
        .Rs2E           (Rs2E),
        .Rs1D           (Rs1D),
        .Rs2D           (Rs2D),
        .RdM            (RdM),
        .RdW            (RdW),
        .RdE            (RdE),
        .RegWriteM      (RegWriteM),
        .RegWriteW      (RegWriteW),
        .ResultSrcE     (ResultSrcE),
        .PCSrcE         (PCSrcE),
        .apb_busy       (apb_busy),
        .ForwardAE      (ForwardAE),
        .ForwardBE      (ForwardBE),
        .StallFetch     (StallFetch),
        .StallDecode    (StallDecode),
        .StallExecute   (StallExecute),
        .StallMemory    (StallMemory),
        .StallWriteback (StallWriteback),
        .FlushDecode    (FlushDecode),
        .FlushExecute   (FlushExecute),
        .FlushWriteback (FlushWriteback)
    );

endmodule