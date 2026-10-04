// Bo nho lenh: 4 KB, luu theo BYTE, lenh ghep kieu big-endian (giong core goc:
// file .mem la moi dong 1 byte hoac 4 byte/dong, byte dau tien = byte cao nhat cua lenh).
module inst_mem #(
    parameter DATA_WIDTH    = 32,
    parameter STORAGE_WIDTH = 8,
    parameter INIT_FILE     = "instr.mem"   // [SUA] bo doc duong dan tu .txt, dung ten file / +PROG=
)(
    input  logic [31:0] A,
    output logic [31:0] RD
);
    // [SUA] mang 0..4095 (core goc khai bao [bfc00fff:bfc00000] nhung lai index bang 12 bit 0..fff)
    logic [STORAGE_WIDTH-1:0] rom_array [0:4095];

    reg [8*128-1:0] fname;
    integer k;
    initial begin
        for (k = 0; k < 4096; k = k + 1) rom_array[k] = 8'h00;
        // +PROG=<file> tren dong lenh se ghi de ten file mac dinh
        if ($value$plusargs("PROG=%s", fname)) $readmemh(fname, rom_array);
        else                                    $readmemh(INIT_FILE, rom_array);
    end

    wire [11:0] addr = A[11:0];
    assign RD = {rom_array[addr], rom_array[addr+12'd1], rom_array[addr+12'd2], rom_array[addr+12'd3]};
endmodule
