module decode_pipeline #(
    parameter DATA_WIDTH = 32
)(
    input  logic                  clk,
    input  logic                  reset, // Bổ sung: Đồng bộ với riscv_core.sv
    input  logic                  stall, // Đổi từ enable sang stall (stall = 1 là giữ nguyên)
    input  logic                  flush,
    input  logic [DATA_WIDTH-1:0] instrF,
    input  logic [DATA_WIDTH-1:0] PCF,
    input  logic [DATA_WIDTH-1:0] PCPlus4F,
    
    output logic [DATA_WIDTH-1:0] instrD,
    output logic [DATA_WIDTH-1:0] PCD,
    output logic [DATA_WIDTH-1:0] PCPlus4D
);

    always_ff @(posedge clk) begin
        if (reset) begin
            instrD   <= 32'b0;
            PCD      <= 32'b0;
            PCPlus4D <= 32'b0;
        end
        else if (!stall) begin // Ưu tiên giữ nguyên trạng thái khi đang bị Stall (chờ APB hoặc Load-Use)
            if (flush) begin 
                instrD   <= 32'b0;
                PCD      <= 32'b0;
                PCPlus4D <= 32'b0;
            end
            else begin
                instrD   <= instrF;
                PCD      <= PCF;
                PCPlus4D <= PCPlus4F;
            end
        end
        // Khi stall == 1: Giữ nguyên instrD, PCD, PCPlus4D
    end

endmodule