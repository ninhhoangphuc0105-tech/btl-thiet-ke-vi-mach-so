`timescale 1ns/1ps

module instr_rom #(
    parameter string INIT_FILE = ""
) (
    input  logic [31:0] addr,
    output logic [31:0] data
);

    localparam logic [31:0] NOP = 32'h0000_0013;

    // Danh cho mo phong neu nap file .mem ngoai
`ifdef SYNTHESIS
    // Khi chay Synthesis (Vivado FPGA hoac Yosys/OpenLane ASIC):
    // Dung bang tra cuu to hop (Hardwired LUT ROM) -> 100% Synthesizable tren moi cong cu!
    always_comb begin
        if (addr[31:10] != 22'd0) begin
            data = NOP;
        end else begin
            case (addr[9:2])
                8'd0:  data = 32'h10000093; // addi x1, x0, 0x100
                8'd1:  data = 32'h20000113; // addi x2, x0, 0x200
                8'd2:  data = 32'h30000193; // addi x3, x0, 0x300
                8'd3:  data = 32'h0a500213; // addi x4, x0, 0xA5
                8'd4:  data = 32'h0040a023; // sw   x4, 0(x1)
                8'd5:  data = 32'h0000a283; // lw   x5, 0(x1)
                8'd6:  data = 32'h0050a023; // sw   x5, 0(x1)
                8'd7:  data = 32'h01400313; // addi x6, x0, 20
                8'd8:  data = 32'h0061a023; // sw   x6, 0(x3)
                8'd9:  data = 32'h00300313; // addi x6, x0, 3
                8'd10: data = 32'h0061a423; // sw   x6, 8(x3)
                8'd11: data = 32'h04800393; // addi x7, x0, 0x48 ('H')
                8'd12: data = 32'h00712023; // sw   x7, 0(x2)
                8'd13: data = 32'h00412403; // lw   x8, 4(x2)
                8'd14: data = 32'hfe041ee3; // bne  x8, x0, w1
                8'd15: data = 32'h04900393; // addi x7, x0, 0x49 ('I')
                8'd16: data = 32'h00712023; // sw   x7, 0(x2)
                8'd17: data = 32'h00412403; // lw   x8, 4(x2)
                8'd18: data = 32'hfe041ee3; // bne  x8, x0, w2
                8'd19: data = 32'h02100393; // addi x7, x0, 0x21 ('!')
                8'd20: data = 32'h00712023; // sw   x7, 0(x2)
                8'd21: data = 32'h00412403; // lw   x8, 4(x2)
                8'd22: data = 32'hfe041ee3; // bne  x8, x0, w3
                8'd23: data = 32'h00c1a483; // lw   x9, 12(x3)
                8'd24: data = 32'hfe048ee3; // beq  x9, x0, w4
                8'd25: data = 32'h0001a423; // sw   x0, 8(x3)
                8'd26: data = 32'h00100513; // addi x10, x0, 1
                8'd27: data = 32'h00a1a623; // sw   x10, 12(x3)
                8'd28: data = 32'h0ff00593; // addi x11, x0, 0xFF
                8'd29: data = 32'h00b0a023; // sw   x11, 0(x1)
                8'd30: data = 32'h00000063; // beq  x0, x0, end
                default: data = NOP;
            endcase
        end
    end
`else
    logic [31:0] rom [0:255];

    initial begin
        for (int i = 0; i < 256; i++)
            rom[i] = NOP;

        rom[0]  = 32'h10000093;
        rom[1]  = 32'h20000113;
        rom[2]  = 32'h30000193;
        rom[3]  = 32'h0a500213;
        rom[4]  = 32'h0040a023;
        rom[5]  = 32'h0000a283;
        rom[6]  = 32'h0050a023;
        rom[7]  = 32'h01400313;
        rom[8]  = 32'h0061a023;
        rom[9]  = 32'h00300313;
        rom[10] = 32'h0061a423;
        rom[11] = 32'h04800393;
        rom[12] = 32'h00712023;
        rom[13] = 32'h00412403;
        rom[14] = 32'hfe041ee3;
        rom[15] = 32'h04900393;
        rom[16] = 32'h00712023;
        rom[17] = 32'h00412403;
        rom[18] = 32'hfe041ee3;
        rom[19] = 32'h02100393;
        rom[20] = 32'h00712023;
        rom[21] = 32'h00412403;
        rom[22] = 32'hfe041ee3;
        rom[23] = 32'h00c1a483;
        rom[24] = 32'hfe048ee3;
        rom[25] = 32'h0001a423;
        rom[26] = 32'h00100513;
        rom[27] = 32'h00a1a623;
        rom[28] = 32'h0ff00593;
        rom[29] = 32'h00b0a023;
        rom[30] = 32'h00000063;

        if (INIT_FILE != "")
            $readmemh(INIT_FILE, rom);
    end

    assign data = (addr[31:10] == 22'd0) ? rom[addr[9:2]] : NOP;
`endif

endmodule