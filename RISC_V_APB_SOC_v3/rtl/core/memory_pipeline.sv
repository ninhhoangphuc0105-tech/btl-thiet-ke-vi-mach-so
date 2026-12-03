module memory_pipeline #(
    parameter DATA_WIDTH = 32,
    parameter REG_FILE_ADDRESS_WIDTH = 5
)(
    input  logic                              clk,
    input  logic                              reset, // Bổ sung: Reset đồng bộ
    input  logic                              stall, // Bổ sung: Giữ nguyên giá trị khi chờ APB (stall = 1)
    
    input  logic                              RegWriteE,
    input  logic [1:0]                        ResultSrcE,
    input  logic                              MemWriteE,
    input  logic [DATA_WIDTH-1:0]             ALUResultE,
    input  logic [DATA_WIDTH-1:0]             WriteDataE,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] RdE,
    input  logic [DATA_WIDTH-1:0]             PCPlus4E,
    input  logic [2:0]                        AddressingControlE,

    input  logic [DATA_WIDTH-1:0]             cacheDataE,
    input  logic                              cachehitE,

    output logic                              RegWriteM,
    output logic [1:0]                        ResultSrcM,
    output logic                              MemWriteM,
    output logic [DATA_WIDTH-1:0]             ALUResultM,
    output logic [DATA_WIDTH-1:0]             WriteDataM,
    output logic [REG_FILE_ADDRESS_WIDTH-1:0] RdM,
    output logic [DATA_WIDTH-1:0]             PCPlus4M,    
    output logic [2:0]                        AddressingControlM,

    output logic [DATA_WIDTH-1:0]             cacheDataM,
    output logic                              cachehitM
);

    always_ff @(posedge clk) begin
        if (reset) begin
            RegWriteM          <= 1'b0;
            ResultSrcM         <= 2'b0;
            MemWriteM          <= 1'b0;
            ALUResultM         <= '0;
            WriteDataM         <= '0;
            RdM                <= '0;
            PCPlus4M           <= '0;
            AddressingControlM <= 3'b0;
            cacheDataM         <= '0;
            cachehitM          <= 1'b0;
        end
        else if (!stall) begin // Chỉ nạp lệnh mới từ tầng EX sang khi APB không bận
            RegWriteM          <= RegWriteE;
            ResultSrcM         <= ResultSrcE;
            MemWriteM          <= MemWriteE;
            ALUResultM         <= ALUResultE;
            WriteDataM         <= WriteDataE;
            RdM                <= RdE;
            PCPlus4M           <= PCPlus4E;
            AddressingControlM <= AddressingControlE;

            cacheDataM         <= cacheDataE;
            cachehitM          <= cachehitE;
        end
        // Khi stall == 1: Giữ nguyên địa chỉ và dữ liệu đang giao tiếp với apb_master
    end
        
endmodule