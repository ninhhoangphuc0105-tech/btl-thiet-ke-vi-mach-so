module writeback_pipeline#(
    parameter DATA_WIDTH = 32,
    parameter REG_FILE_ADDRESS_WIDTH = 5
)(
    input  logic                              clk,
    input  logic                              reset, // Bổ sung: Reset đồng bộ
    input  logic                              stall, // Bổ sung: Giữ nguyên khi chờ APB (stall = 1)
    input  logic                              flush, // Bổ sung: Chèn NOP khi tầng MEM đang chờ APB
    
    input  logic                              RegWriteM,
    input  logic [1:0]                        ResultSrcM,
    input  logic [DATA_WIDTH-1:0]             ALUResultM,
    input  logic [DATA_WIDTH-1:0]             ReadDataM,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] RdM,
    input  logic [DATA_WIDTH-1:0]             PCPlus4M,

    output logic                              RegWriteW,
    output logic [1:0]                        ResultSrcW,
    output logic [DATA_WIDTH-1:0]             ALUResultW,
    output logic [DATA_WIDTH-1:0]             ReadDataW,
    output logic [REG_FILE_ADDRESS_WIDTH-1:0] RdW,
    output logic [DATA_WIDTH-1:0]             PCPlus4W
);

    always_ff @(posedge clk) begin
        if (reset) begin
            ALUResultW <= '0;
            ReadDataW  <= '0;
            RdW        <= '0;
            PCPlus4W   <= '0;
            RegWriteW  <= 1'b0;
            ResultSrcW <= 2'b0;
        end
        else if (!stall) begin
            if (flush) begin
                ALUResultW <= '0;
                ReadDataW  <= '0;
                RdW        <= '0;
                PCPlus4W   <= '0;
                RegWriteW  <= 1'b0;
                ResultSrcW <= 2'b0;
            end
            else begin
                ALUResultW <= ALUResultM;
                ReadDataW  <= ReadDataM;
                RdW        <= RdM;
                PCPlus4W   <= PCPlus4M;
                RegWriteW  <= RegWriteM;
                ResultSrcW <= ResultSrcM;
            end
        end
    end

endmodule