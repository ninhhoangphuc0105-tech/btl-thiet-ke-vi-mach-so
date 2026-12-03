module memory #(
    parameter DATA_WIDTH = 32
)(
    input  logic clk,
    
    // Tín hiệu từ thanh ghi memory_pipeline (EX/MEM) đưa vào
    input  logic [DATA_WIDTH-1:0] ALUResultM,
    input  logic [DATA_WIDTH-1:0] WriteDataM,
    input  logic                  MemWriteM,
    input  logic                  MemReadM,          // Bổ sung: Báo có lệnh Load (ví dụ: ResultSrcM == 2'b01)
    input  logic [2:0]            AddressingControlM, // funct3: 000(B), 001(H), 010(W), 100(BU), 101(HU)

    // Giao tiếp với apb_master.sv (ở ngoài riscv_core)
    output logic [DATA_WIDTH-1:0] dmem_addr,         // Nối tới cổng địa chỉ của apb_master
    output logic [DATA_WIDTH-1:0] dmem_wdata,        // Nối tới cổng dữ liệu ghi của apb_master
    output logic                  dmem_we,           // Nối tới cổng cho phép ghi (Write Enable)
    output logic                  dmem_re,           // Nối tới cổng cho phép đọc (Read Enable)
    output logic [2:0]            dmem_size,         // (Tùy chọn) Xuất funct3 nếu apb_master có hỗ trợ PSTRB
    input  logic [DATA_WIDTH-1:0] dmem_rdata,        // Nhận dữ liệu 32-bit đọc về từ apb_master

    // Xuất dữ liệu đọc đã xử lý sang thanh ghi writeback_pipeline (MEM/WB)
    output logic [DATA_WIDTH-1:0] ReadDataM
);

    // 1. Xuất tín hiệu điều khiển và dữ liệu ra apb_master
    assign dmem_addr  = ALUResultM;
    assign dmem_wdata = WriteDataM;
    assign dmem_we    = MemWriteM;
    assign dmem_re    = MemReadM;
    assign dmem_size  = AddressingControlM;

    // 2. Xử lý dữ liệu đọc về từ APB theo AddressingControlM (funct3)
    // Nếu apb_master.sv của bạn đã tự cắt Byte/Halfword thì chỉ cần: assign ReadDataM = dmem_rdata;
    // Nếu apb_master.sv trả về nguyên 32-bit từ ngoại vi, khối dưới đây sẽ lọc đúng chuẩn RISC-V:
    always_comb begin
        case (AddressingControlM)
            3'b000:  ReadDataM = {{24{dmem_rdata[7]}},  dmem_rdata[7:0]};   // LB  (Load Byte - mở rộng dấu)
            3'b001:  ReadDataM = {{16{dmem_rdata[15]}}, dmem_rdata[15:0]};  // LH  (Load Halfword - mở rộng dấu)
            3'b010:  ReadDataM = dmem_rdata;                                // LW  (Load Word - 32 bit)
            3'b100:  ReadDataM = {24'b0, dmem_rdata[7:0]};                  // LBU (Load Byte Unsigned)
            3'b101:  ReadDataM = {16'b0, dmem_rdata[15:0]};                 // LHU (Load Halfword Unsigned)
            default: ReadDataM = dmem_rdata;
        endcase
    end

endmodule