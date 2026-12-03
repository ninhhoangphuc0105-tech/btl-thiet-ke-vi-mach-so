module hazard_unit #(
    parameter REG_FILE_ADDRESS_WIDTH = 5
)(
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] Rs1E,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] Rs2E,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] Rs1D,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] Rs2D,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] RdM,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] RdW,
    input  logic [REG_FILE_ADDRESS_WIDTH-1:0] RdE,
    input  logic                              RegWriteM,
    input  logic                              RegWriteW,
    input  logic [1:0]                        ResultSrcE,
    input  logic                              PCSrcE,
    
    // Bổ sung: Tín hiệu báo bận từ apb_master / stall_unit
    // (Bằng 1 khi tầng MEM đang đọc/ghi APB nhưng giao dịch chưa hoàn tất)
    input  logic                              apb_busy,

    // Tín hiệu điều khiển Forwarding
    output logic [1:0]                        ForwardAE,
    output logic [1:0]                        ForwardBE,
    
    // Tín hiệu Stall cho cả 5 tầng
    output logic                              StallFetch,
    output logic                              StallDecode,
    output logic                              StallExecute,
    output logic                              StallMemory,
    output logic                              StallWriteback,
    
    // Tín hiệu Flush (Xóa lệnh thành NOP)
    output logic                              FlushDecode,
    output logic                              FlushExecute,
    output logic                              FlushWriteback
);
    logic loadInstrStall;

    always_comb begin
        // 1. Xử lý Data Hazard bằng Forwarding (EX/MEM ưu tiên hơn MEM/WB)
        if ((Rs1E == RdM) && RegWriteM && (Rs1E != 0))      
            ForwardAE = 2'b10;
        else if ((Rs1E == RdW) && RegWriteW && (Rs1E != 0)) 
            ForwardAE = 2'b01;
        else                                                
            ForwardAE = 2'b00;

        if ((Rs2E == RdM) && RegWriteM && (Rs2E != 0))      
            ForwardBE = 2'b10;
        else if ((Rs2E == RdW) && RegWriteW && (Rs2E != 0)) 
            ForwardBE = 2'b01;
        else                                                
            ForwardBE = 2'b00;
        
        // 2. Phát hiện Load-Use Hazard (Lệnh Load ở EX trùng thanh ghi nguồn ở ID)
        loadInstrStall = (ResultSrcE == 2'b01) && (RdE != '0) && ((RdE == Rs1D) || (RdE == Rs2D));

        // 3. Tín hiệu Stall cho 5 tầng:
        // - Khi chờ APB (apb_busy = 1): Đóng băng toàn bộ 5 tầng (IF, ID, EX, MEM, WB)
        // - Khi gặp Load-Use (loadInstrStall = 1): Chỉ dừng tầng IF và ID
        StallFetch     = loadInstrStall | apb_busy;
        StallDecode    = loadInstrStall | apb_busy;
        StallExecute   = apb_busy;
        StallMemory    = apb_busy;
        StallWriteback = apb_busy;

        // 4. Tín hiệu Flush:
        // Lưu ý: Khi apb_busy == 1, các thanh ghi pipeline đã bị khóa bởi (!stall) ở bên trong
        // nên các tín hiệu Flush bên dưới sẽ tự động chờ đến khi hết apb_busy mới có hiệu lực.
        FlushDecode    = PCSrcE;
        FlushExecute   = loadInstrStall | PCSrcE;
        FlushWriteback = 1'b0; // Giữ bằng 0 vì writeback_pipeline đã dùng StallWriteback để đóng băng
    end

endmodule