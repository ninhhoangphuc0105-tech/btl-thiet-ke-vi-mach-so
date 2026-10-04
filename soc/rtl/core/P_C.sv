module P_C #(
    parameter WIDTH = 32
)(
    input  logic              rst,
    input  logic              clk,
    input  logic              stall,        // [THEM] 1 = dong bang PC
    input  logic [1:0]        PCsrc,
    input  logic [WIDTH-1:0]  ALUResult,
    input  logic [WIDTH-1:0]  ImmEXT,
    output logic [WIDTH-1:0]  PC,
    output logic [WIDTH-1:0]  PCPlus4
);
    logic [WIDTH-1:0] PCNext;
    logic [WIDTH-1:0] PCTarget;

    always_comb begin
        PCTarget = PC + ImmEXT;
        PCPlus4  = PC + 4;
        case (PCsrc)
            2'b00:   PCNext = PCPlus4;
            2'b01:   PCNext = PCTarget;
            2'b10:   PCNext = {ALUResult[31:2], 2'b00};  // JALR: bit thap luon 00
            default: PCNext = PCPlus4;                   // [THEM] tranh latch
        endcase
    end

    always_ff @(posedge clk or posedge rst) begin
        if (rst)         PC <= 32'hbfc00000;
        else if (!stall) PC <= PCNext;                   // [THEM] stall -> giu nguyen
    end
endmodule
