`timescale 1ns/1ps

// =====================================================================
// CORE RANDOM TEST  (core PIPELINE 5 tang, chi test riscv_core - khong co APB/SoC)
//
//  FILE NAY DUOC SINH TU DONG boi scripts/gen_core_tests.py - dung sua tay.
//
//  Moi chuong trinh duoc chay 3 lan voi 3 kieu bo nho du lieu:
//     mode 0: tra loi ngay                  (mem_ready = mem_valid)
//     mode 1: tre co dinh 3 chu ky          (kiem tra stall APB)
//     mode 2: tre ngau nhien 0..3 chu ky    (giong ngoai vi cham/nhanh xen ke)
//
//  Cac kiem tra:
//     1. Gia tri cuoi cung cua x1..x31 va x0 == 0         (mo hinh tham chieu Python)
//     2. Noi dung RAM cuoi cung                            (store sai duong khong duoc ghi)
//     3. THU TU + DIA CHI + DU LIEU cua tung giao dich bus (khong co giao dich thua/thieu)
//     4. PC dung yen o chu ky sau khi debug_stall = 1
//     5. Trong luc APB ban (mem_valid & ~mem_ready): dia chi/du lieu/huong khong duoc doi
//     6. mode 0: khong co chu ky ban; mode 1: so chu ky ban == 3 x so giao dich
//     7. debug_pc / instr_addr / mem_valid / mem_write khong bi X sau reset
// =====================================================================
module tb_core_random;

    localparam integer NT    = 24;     // so chuong trinh
    localparam integer MAXI  = 128;        // so lenh toi da / chuong trinh
    localparam integer MAXTX = 256;        // so giao dich bus toi da / chuong trinh
    localparam [31:0]  NOP   = 32'h0000_0013;

    logic clk   = 1'b0;
    logic reset = 1'b1;

    logic [31:0] instr_addr, instruction;
    logic        mem_valid, mem_write;
    logic [31:0] mem_addr, mem_wdata, mem_rdata;
    logic        mem_ready;
    logic [31:0] debug_pc, debug_alu_result;
    logic        debug_stall;

    riscv_core dut (
        .clk(clk), .reset(reset),
        .instr_addr(instr_addr), .instruction(instruction),
        .mem_valid(mem_valid), .mem_write(mem_write),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata),
        .mem_rdata(mem_rdata), .mem_ready(mem_ready),
        .debug_pc(debug_pc), .debug_alu_result(debug_alu_result),
        .debug_stall(debug_stall)
    );

    always #5 clk = ~clk;

    // ---------------------------------------------------------------
    // Bang chuong trinh + ket qua mong doi (do mo hinh Python tinh)
    // ---------------------------------------------------------------
    logic [31:0] prog_mem  [0:NT*MAXI-1];
    logic [31:0] exp_reg   [0:NT*32-1];
    logic [31:0] exp_mem   [0:NT*64-1];
    logic        exp_tx_w  [0:NT*MAXTX-1];
    logic [31:0] exp_tx_a  [0:NT*MAXTX-1];
    logic [31:0] exp_tx_d  [0:NT*MAXTX-1];
    logic [31:0] halt_pc_t [0:NT-1];
    integer      ntx_t     [0:NT-1];
    string       pname     [0:NT-1];

    task P(input integer t, input integer i, input [31:0] w);
        prog_mem[t*MAXI + i] = w;
    endtask
    task E(input integer t, input integer r, input [31:0] v);
        exp_reg[t*32 + r] = v;
    endtask
    task W(input integer t, input integer k, input [31:0] v);
        exp_mem[t*64 + k] = v;
    endtask
    task X(input integer t, input integer i, input w, input [31:0] a, input [31:0] d);
        exp_tx_w[t*MAXTX + i] = w;
        exp_tx_a[t*MAXTX + i] = a;
        exp_tx_d[t*MAXTX + i] = d;
    endtask

    // ---------------------------------------------------------------
    // ROM lenh
    // ---------------------------------------------------------------
    integer cur = 0;
    assign instruction = (instr_addr[31:9] == 23'd0) ? prog_mem[cur*MAXI + instr_addr[8:2]] : NOP;

    // ---------------------------------------------------------------
    // RAM du lieu co wait state
    // ---------------------------------------------------------------
    logic [31:0] ram [0:255];
    integer      mode      = 0;
    integer      cur_wait  = 0;
    integer      wait_cnt  = 0;
    logic [15:0] lfsr      = 16'hACE1;

    assign mem_rdata = ram[mem_addr[9:2]];
    assign mem_ready = mem_valid && (wait_cnt >= cur_wait);

    always @(posedge clk) begin
        if (reset) begin
            wait_cnt <= 0;
            cur_wait <= (mode == 1) ? 3 : 0;
        end else begin
            if (mem_valid && !mem_ready) wait_cnt <= wait_cnt + 1;
            else                         wait_cnt <= 0;

            if (!mem_valid || mem_ready) begin      // chon do tre cho giao dich ke tiep
                cur_wait <= (mode == 0) ? 0 : (mode == 1) ? 3 : {30'd0, lfsr[1:0]};
                lfsr     <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
            end

            if (mem_valid && mem_write && mem_ready)
                ram[mem_addr[9:2]] <= mem_wdata;    // ghi dung 1 lan, luc bo nho san sang
        end
    end

    // ---------------------------------------------------------------
    // Giam sat
    // ---------------------------------------------------------------
    integer errors      = 0;
    integer tx_n        = 0;
    integer busy_cycles = 0;
    logic   running     = 1'b0;

    logic [31:0] pc_prev, ma_prev, md_prev;
    logic        stall_prev, busy_prev, mw_prev;
    logic        busy_now;
    integer      xi;

    always @(posedge clk) begin
        busy_now = mem_valid && !mem_ready;
        if (running) begin
            // 4. PC khong doi o suon clock ngay sau chu ky debug_stall = 1
            if (stall_prev && debug_pc !== pc_prev) begin
                $display("  LOI  [%0t] PC doi 0x%h -> 0x%h trong luc stall", $time, pc_prev, debug_pc);
                errors = errors + 1;
            end
            // 5. giao dich bus phai on dinh khi chua xong
            if (busy_prev && (mem_addr !== ma_prev || mem_wdata !== md_prev || mem_write !== mw_prev)) begin
                $display("  LOI  [%0t] giao dich bus doi khi chua hoan tat (addr 0x%h->0x%h)", $time, ma_prev, mem_addr);
                errors = errors + 1;
            end
            if (busy_now) busy_cycles = busy_cycles + 1;

            // 3. moi giao dich hoan tat phai khop thu tu / dia chi / du lieu mong doi
            if (mem_valid && mem_ready) begin
                if (tx_n >= ntx_t[cur]) begin
                    $display("  LOI  [%0t] giao dich THUA: %s addr=0x%h", $time, mem_write ? "WRITE" : "READ", mem_addr);
                    errors = errors + 1;
                end else begin
                    xi = cur*MAXTX + tx_n;
                    if (mem_write !== exp_tx_w[xi] || mem_addr !== exp_tx_a[xi] ||
                        (mem_write && mem_wdata !== exp_tx_d[xi])) begin
                        $display("  LOI  giao dich #%0d: co %s addr=0x%h data=0x%h, mong doi %s addr=0x%h data=0x%h",
                                 tx_n, mem_write ? "WRITE" : "READ ", mem_addr, mem_wdata,
                                 exp_tx_w[xi] ? "WRITE" : "READ ", exp_tx_a[xi], exp_tx_d[xi]);
                        errors = errors + 1;
                    end
                end
                tx_n = tx_n + 1;
            end
        end
        pc_prev    <= debug_pc;
        stall_prev <= debug_stall;
        ma_prev    <= mem_addr;
        md_prev    <= mem_wdata;
        mw_prev    <= mem_write;
        busy_prev  <= busy_now;
    end

    // 7. khong co X tren cac tin hieu dieu khien quan trong
    always @(negedge clk) begin
        if (running && $isunknown({debug_pc, instr_addr, mem_valid, mem_write})) begin
            $display("  LOI  [%0t] tin hieu dieu khien bi X (pc=%h valid=%b write=%b)", $time, debug_pc, mem_valid, mem_write);
            errors = errors + 1;
        end
    end

    // ---------------------------------------------------------------
    // Chay 1 chuong trinh o 1 mode, cham diem
    // ---------------------------------------------------------------
    task automatic run_case(input integer t, input integer md);
        integer to, r, k, errs0;
        logic [31:0] got;
        begin
            errs0 = errors;
            cur   = t;
            mode  = md;
            for (k = 0; k < 256; k = k + 1) ram[k] = k * 32'h01000193 + 32'hCAFE0000;
            tx_n = 0;  busy_cycles = 0;  running = 1'b0;

            reset = 1'b1;
            // Register file KHONG co reset (giong phan cung that) -> xoa tay truoc moi lan chay
            for (r = 0; r < 32; r = r + 1) dut.decode.register_file.reg_file[r] = 32'd0;
            repeat (3) @(posedge clk);
            #1 reset = 1'b0;
            running = 1'b1;

            to = 0;
            while (debug_pc !== halt_pc_t[t] && to < 30000) begin
                @(posedge clk);
                to = to + 1;
            end
            if (to >= 30000) begin
                $display("  LOI  TIMEOUT: PC = 0x%h, chua toi lenh halt 0x%h", debug_pc, halt_pc_t[t]);
                errors = errors + 1;
            end
            repeat (80) @(posedge clk);          // cho cac lenh cuoi ra khoi pipeline
            #1;
            running = 1'b0;

            // 1. thanh ghi
            got = dut.decode.register_file.reg_file[0];
            if (got !== 32'd0) begin
                $display("  LOI  x0 = 0x%08h (phai bang 0)", got);
                errors = errors + 1;
            end
            for (r = 1; r < 32; r = r + 1) begin
                got = dut.decode.register_file.reg_file[r];
                if (got !== exp_reg[t*32 + r]) begin
                    $display("  LOI  x%0d = 0x%08h, mong doi 0x%08h", r, got, exp_reg[t*32 + r]);
                    errors = errors + 1;
                end
            end
            // 2. bo nho
            for (k = 0; k < 64; k = k + 1) begin
                if (ram[k] !== exp_mem[t*64 + k]) begin
                    $display("  LOI  ram[%0d] = 0x%08h, mong doi 0x%08h", k, ram[k], exp_mem[t*64 + k]);
                    errors = errors + 1;
                end
            end
            // 3. so giao dich
            if (tx_n !== ntx_t[t]) begin
                $display("  LOI  so giao dich bus = %0d, mong doi %0d", tx_n, ntx_t[t]);
                errors = errors + 1;
            end
            // 6. so chu ky ban
            if (md == 0 && busy_cycles !== 0) begin
                $display("  LOI  mode 0 nhung co %0d chu ky ban", busy_cycles);
                errors = errors + 1;
            end
            if (md == 1 && busy_cycles !== 3 * tx_n) begin
                $display("  LOI  mode 1: %0d chu ky ban, mong doi %0d (=3 x %0d giao dich)", busy_cycles, 3 * tx_n, tx_n);
                errors = errors + 1;
            end

            $display("  [%0d] %-34s mode %0d : %0d giao dich, %0d chu ky ban -> %s",
                     t, pname[t], md, tx_n, busy_cycles, (errors == errs0) ? "OK" : "LOI");
        end
    endtask

    // ---------------------------------------------------------------
    // Chuong trinh chinh
    // ---------------------------------------------------------------
    integer ti, mi;
    initial begin
        for (ti = 0; ti < NT*MAXI; ti = ti + 1) prog_mem[ti] = NOP;
        for (ti = 0; ti < NT*32;   ti = ti + 1) exp_reg[ti]  = 32'd0;
        for (ti = 0; ti < NT*64;   ti = ti + 1) exp_mem[ti]  = (ti % 64) * 32'h01000193 + 32'hCAFE0000;
        for (ti = 0; ti < NT*MAXTX; ti = ti + 1) begin
            exp_tx_w[ti] = 1'b0;  exp_tx_a[ti] = 32'd0;  exp_tx_d[ti] = 32'd0;
        end

        // ---------- [0] random_seed_0 ----------
        pname[0] = "random_seed_0"; halt_pc_t[0] = 32'hB0; ntx_t[0] = 3;
        P(0,  0,32'hDBA2E0B7);   // 0x000: lui  x1,0xDBA2E
        P(0,  1,32'hB2C08093);   // 0x004: addi x1,x1,-1236
        P(0,  2,32'hC9871137);   // 0x008: lui  x2,0xC9871
        P(0,  3,32'h34B10113);   // 0x00C: addi x2,x2,843
        P(0,  4,32'h2039A1B7);   // 0x010: lui  x3,0x2039A
        P(0,  5,32'h6F918193);   // 0x014: addi x3,x3,1785
        P(0,  6,32'h54DE6237);   // 0x018: lui  x4,0x54DE6
        P(0,  7,32'h5FF20213);   // 0x01C: addi x4,x4,1535
        P(0,  8,32'h42B8B2B7);   // 0x020: lui  x5,0x42B8B
        P(0,  9,32'hF1928293);   // 0x024: addi x5,x5,-231
        P(0, 10,32'h7B3DE337);   // 0x028: lui  x6,0x7B3DE
        P(0, 11,32'h3A730313);   // 0x02C: addi x6,x6,935
        P(0, 12,32'hFA48A3B7);   // 0x030: lui  x7,0xFA48A
        P(0, 13,32'hE7F38393);   // 0x034: addi x7,x7,-385
        P(0, 14,32'hBBA31437);   // 0x038: lui  x8,0xBBA31
        P(0, 15,32'hF4940413);   // 0x03C: addi x8,x8,-183
        P(0, 16,32'h05400E13);   // 0x040: addi x28,x0,84
        P(0, 17,32'hFF8E0067);   // 0x044: jalr x0,-8(x28)
        P(0, 18,32'h0F800F13);   // 0x048: addi x30,x0,248
        P(0, 19,32'h007F2023);   // 0x04C: sw   x7,0(x30)
        P(0, 20,32'h00849463);   // 0x050: bne  x9,x8,+8
        P(0, 21,32'h06C02103);   // 0x054: lw   x2,108(x0)
        P(0, 22,32'h00008333);   // 0x058: add  x6,x1,x0
        P(0, 23,32'h3CF942B7);   // 0x05C: lui  x5,0x3CF94
        P(0, 24,32'h00424033);   // 0x060: xor  x0,x4,x4
        P(0, 25,32'h408382B3);   // 0x064: sub  x5,x7,x8
        P(0, 26,32'h0001D093);   // 0x068: srli x1,x3,0
        P(0, 27,32'h02400F13);   // 0x06C: addi x30,x0,36
        P(0, 28,32'h001F2023);   // 0x070: sw   x1,0(x30)
        P(0, 29,32'h00300E93);   // 0x074: addi x29,x0,3
        P(0, 30,32'h00649033);   // 0x078: sll  x0,x9,x6
        P(0, 31,32'hFFFE8E93);   // 0x07C: addi x29,x29,-1
        P(0, 32,32'hFE0E9CE3);   // 0x080: bne  x29,x0,-8
        P(0, 33,32'h00300E93);   // 0x084: addi x29,x0,3
        P(0, 34,32'h01F25113);   // 0x088: srli x2,x4,2047
        P(0, 35,32'hFF834393);   // 0x08C: xori x7,x6,-8
        P(0, 36,32'hFFFE8E93);   // 0x090: addi x29,x29,-1
        P(0, 37,32'hFE0E9AE3);   // 0x094: bne  x29,x0,-12
        P(0, 38,32'h80053393);   // 0x098: sltiu x7,x10,-2048
        P(0, 39,32'h0C802283);   // 0x09C: lw   x5,200(x0)
        P(0, 40,32'h00200E93);   // 0x0A0: addi x29,x0,2
        P(0, 41,32'h01F1C213);   // 0x0A4: xori x4,x3,31
        P(0, 42,32'hFFFE8E93);   // 0x0A8: addi x29,x29,-1
        P(0, 43,32'hFE0E9CE3);   // 0x0AC: bne  x29,x0,-8
        P(0, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(0, 1,32'h2039A6F9);
        E(0, 3,32'h2039A6F9);
        E(0, 4,32'h2039A6E6);
        E(0, 5,32'hFCFE4EB6);
        E(0, 6,32'hDBA2DB2C);
        E(0, 7,32'h00000001);
        E(0, 8,32'hBBA30F49);
        E(0,28,32'h00000054);
        E(0,30,32'h00000024);
        W(0, 0,32'hFA489E7F);
        W(0, 9,32'h2039A6F9);
        X(0,  0,1'b1,32'h000,32'hFA489E7F);
        X(0,  1,1'b1,32'h024,32'h2039A6F9);
        X(0,  2,1'b0,32'h0C8,32'h00000000);
        // ---------- [1] random_seed_1 ----------
        pname[1] = "random_seed_1"; halt_pc_t[1] = 32'hB0; ntx_t[1] = 2;
        P(1,  0,32'h1E0440B7);   // 0x000: lui  x1,0x1E044
        P(1,  1,32'hE5608093);   // 0x004: addi x1,x1,-426
        P(1,  2,32'h2EBB7137);   // 0x008: lui  x2,0x2EBB7
        P(1,  3,32'h41210113);   // 0x00C: addi x2,x2,1042
        P(1,  4,32'h5208C1B7);   // 0x010: lui  x3,0x5208C
        P(1,  5,32'h50318193);   // 0x014: addi x3,x3,1283
        P(1,  6,32'hBFBAE237);   // 0x018: lui  x4,0xBFBAE
        P(1,  7,32'h4D420213);   // 0x01C: addi x4,x4,1236
        P(1,  8,32'h65EDF2B7);   // 0x020: lui  x5,0x65EDF
        P(1,  9,32'h99F28293);   // 0x024: addi x5,x5,-1633
        P(1, 10,32'h0FAFD337);   // 0x028: lui  x6,0xFAFD
        P(1, 11,32'h7C730313);   // 0x02C: addi x6,x6,1991
        P(1, 12,32'h600583B7);   // 0x030: lui  x7,0x60058
        P(1, 13,32'hCC138393);   // 0x034: addi x7,x7,-831
        P(1, 14,32'h09B94437);   // 0x038: lui  x8,0x9B94
        P(1, 15,32'hB3B40413);   // 0x03C: addi x8,x8,-1221
        P(1, 16,32'h0021D863);   // 0x040: bge  x3,x2,+16
        P(1, 17,32'h08902023);   // 0x044: sw   x9,128(x0)
        P(1, 18,32'h0071B333);   // 0x048: sltu x6,x3,x7
        P(1, 19,32'h7FF34513);   // 0x04C: xori x10,x6,2047
        P(1, 20,32'h0050B513);   // 0x050: sltiu x10,x1,5
        P(1, 21,32'h40448333);   // 0x054: sub  x6,x9,x4
        P(1, 22,32'h00836533);   // 0x058: or   x10,x6,x8
        P(1, 23,32'h01F15193);   // 0x05C: srli x3,x2,-1
        P(1, 24,32'h00C002EF);   // 0x060: jal  x5,+12
        P(1, 25,32'h03002103);   // 0x064: lw   x2,48(x0)
        P(1, 26,32'h40155113);   // 0x068: srai x2,x10,1
        P(1, 27,32'h00628433);   // 0x06C: add  x8,x5,x6
        P(1, 28,32'h08402C23);   // 0x070: sw   x4,152(x0)
        P(1, 29,32'h08C00E13);   // 0x074: addi x28,x0,140
        P(1, 30,32'hFF8E04E7);   // 0x078: jalr x9,-8(x28)
        P(1, 31,32'h00116113);   // 0x07C: ori  x2,x2,1
        P(1, 32,32'h02802103);   // 0x080: lw   x2,40(x0)
        P(1, 33,32'h00816533);   // 0x084: or   x10,x2,x8
        P(1, 34,32'h40145113);   // 0x088: srai x2,x8,1
        P(1, 35,32'h01F15513);   // 0x08C: srli x10,x2,-1
        P(1, 36,32'h00116413);   // 0x090: ori  x8,x2,1
        P(1, 37,32'h01F1D393);   // 0x094: srli x7,x3,-1
        P(1, 38,32'h08402423);   // 0x098: sw   x4,136(x0)
        P(1, 39,32'hBB81D037);   // 0x09C: lui  x0,0xBB81D
        P(1, 40,32'h0100046F);   // 0x0A0: jal  x8,+16
        P(1, 41,32'h0012E1B3);   // 0x0A4: or   x3,x5,x1
        P(1, 42,32'h0C202223);   // 0x0A8: sw   x2,196(x0)
        P(1, 43,32'h0E602223);   // 0x0AC: sw   x6,228(x0)
        P(1, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(1, 1,32'h1E043E56);
        E(1, 2,32'h20228DC8);
        E(1, 4,32'hBFBAE4D4);
        E(1, 5,32'h00000064);
        E(1, 6,32'h40451B2C);
        E(1, 8,32'h000000A4);
        E(1, 9,32'h0000007C);
        E(1,28,32'h0000008C);
        W(1,34,32'hBFBAE4D4);
        W(1,38,32'hBFBAE4D4);
        X(1,  0,1'b1,32'h098,32'hBFBAE4D4);
        X(1,  1,1'b1,32'h088,32'hBFBAE4D4);
        // ---------- [2] random_seed_2 ----------
        pname[2] = "random_seed_2"; halt_pc_t[2] = 32'hB0; ntx_t[2] = 5;
        P(2,  0,32'hD7AE10B7);   // 0x000: lui  x1,0xD7AE1
        P(2,  1,32'hF1108093);   // 0x004: addi x1,x1,-239
        P(2,  2,32'h49A02137);   // 0x008: lui  x2,0x49A02
        P(2,  3,32'hC2B10113);   // 0x00C: addi x2,x2,-981
        P(2,  4,32'h8E0D51B7);   // 0x010: lui  x3,0x8E0D5
        P(2,  5,32'h77C18193);   // 0x014: addi x3,x3,1916
        P(2,  6,32'h4106B237);   // 0x018: lui  x4,0x4106B
        P(2,  7,32'hAFB20213);   // 0x01C: addi x4,x4,-1285
        P(2,  8,32'hDEEC32B7);   // 0x020: lui  x5,0xDEEC3
        P(2,  9,32'h98A28293);   // 0x024: addi x5,x5,-1654
        P(2, 10,32'h7BEB7337);   // 0x028: lui  x6,0x7BEB7
        P(2, 11,32'hF3730313);   // 0x02C: addi x6,x6,-201
        P(2, 12,32'h14A8D3B7);   // 0x030: lui  x7,0x14A8D
        P(2, 13,32'h57938393);   // 0x034: addi x7,x7,1401
        P(2, 14,32'h0E45A437);   // 0x038: lui  x8,0xE45A
        P(2, 15,32'hC2540413);   // 0x03C: addi x8,x8,-987
        P(2, 16,32'h008002EF);   // 0x040: jal  x5,+8
        P(2, 17,32'hA8F06513);   // 0x044: ori  x10,x0,-1393
        P(2, 18,32'h00300E93);   // 0x048: addi x29,x0,3
        P(2, 19,32'h40238133);   // 0x04C: sub  x2,x7,x2
        P(2, 20,32'h01F39513);   // 0x050: slli x10,x7,-1
        P(2, 21,32'h4094D133);   // 0x054: sra  x2,x9,x9
        P(2, 22,32'hFFFE8E93);   // 0x058: addi x29,x29,-1
        P(2, 23,32'hFE0E98E3);   // 0x05C: bne  x29,x0,-16
        P(2, 24,32'h40238133);   // 0x060: sub  x2,x7,x2
        P(2, 25,32'h0FC02203);   // 0x064: lw   x4,252(x0)
        P(2, 26,32'h00522093);   // 0x068: slti x1,x4,5
        P(2, 27,32'h07800E13);   // 0x06C: addi x28,x0,120
        P(2, 28,32'h000E0367);   // 0x070: jalr x6,0(x28)
        P(2, 29,32'h0F002203);   // 0x074: lw   x4,240(x0)
        P(2, 30,32'hFFF10093);   // 0x078: addi x1,x2,-1
        P(2, 31,32'h0003F493);   // 0x07C: andi x9,x7,0
        P(2, 32,32'h01F38493);   // 0x080: addi x9,x7,31
        P(2, 33,32'h40A00033);   // 0x084: sub  x0,x0,x10
        P(2, 34,32'h09800E13);   // 0x088: addi x28,x0,152
        P(2, 35,32'hFF8E0267);   // 0x08C: jalr x4,-8(x28)
        P(2, 36,32'h0C502E23);   // 0x090: sw   x5,220(x0)
        P(2, 37,32'h00444863);   // 0x094: blt  x8,x4,+16
        P(2, 38,32'h08702223);   // 0x098: sw   x7,132(x0)
        P(2, 39,32'h08400F13);   // 0x09C: addi x30,x0,132
        P(2, 40,32'h000F2023);   // 0x0A0: sw   x0,0(x30)
        P(2, 41,32'h08A02E23);   // 0x0A4: sw   x10,156(x0)
        P(2, 42,32'h00244233);   // 0x0A8: xor  x4,x8,x2
        P(2, 43,32'hFFF12513);   // 0x0AC: slti x10,x2,-1
        P(2, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(2, 1,32'h14A8D578);
        E(2, 2,32'h14A8D579);
        E(2, 3,32'h8E0D577C);
        E(2, 4,32'h1AED495C);
        E(2, 5,32'h00000044);
        E(2, 6,32'h00000074);
        E(2, 7,32'h14A8D579);
        E(2, 8,32'h0E459C25);
        E(2, 9,32'h14A8D598);
        E(2,28,32'h00000098);
        E(2,30,32'h00000084);
        W(2,33,32'h00000000);
        W(2,39,32'h80000000);
        W(2,55,32'h00000044);
        X(2,  0,1'b0,32'h0FC,32'h00000000);
        X(2,  1,1'b1,32'h0DC,32'h00000044);
        X(2,  2,1'b1,32'h084,32'h14A8D579);
        X(2,  3,1'b1,32'h084,32'h00000000);
        X(2,  4,1'b1,32'h09C,32'h80000000);
        // ---------- [3] random_seed_3 ----------
        pname[3] = "random_seed_3"; halt_pc_t[3] = 32'hB0; ntx_t[3] = 2;
        P(3,  0,32'hFEA380B7);   // 0x000: lui  x1,0xFEA38
        P(3,  1,32'h38508093);   // 0x004: addi x1,x1,901
        P(3,  2,32'h7163F137);   // 0x008: lui  x2,0x7163F
        P(3,  3,32'h6D210113);   // 0x00C: addi x2,x2,1746
        P(3,  4,32'hE4B8A1B7);   // 0x010: lui  x3,0xE4B8A
        P(3,  5,32'h68118193);   // 0x014: addi x3,x3,1665
        P(3,  6,32'hCEE9B237);   // 0x018: lui  x4,0xCEE9B
        P(3,  7,32'h8D420213);   // 0x01C: addi x4,x4,-1836
        P(3,  8,32'hAB7822B7);   // 0x020: lui  x5,0xAB782
        P(3,  9,32'hA1D28293);   // 0x024: addi x5,x5,-1507
        P(3, 10,32'hF37A8337);   // 0x028: lui  x6,0xF37A8
        P(3, 11,32'h67130313);   // 0x02C: addi x6,x6,1649
        P(3, 12,32'h2CFFE3B7);   // 0x030: lui  x7,0x2CFFE
        P(3, 13,32'h17138393);   // 0x034: addi x7,x7,369
        P(3, 14,32'hAD613437);   // 0x038: lui  x8,0xAD613
        P(3, 15,32'h90E40413);   // 0x03C: addi x8,x8,-1778
        P(3, 16,32'h0014F863);   // 0x040: bgeu x9,x1,+16
        P(3, 17,32'h41F35393);   // 0x044: srai x7,x6,-1
        P(3, 18,32'h0072D0B3);   // 0x048: srl  x1,x5,x7
        P(3, 19,32'h08402023);   // 0x04C: sw   x4,128(x0)
        P(3, 20,32'h0100026F);   // 0x050: jal  x4,+16
        P(3, 21,32'h04A02223);   // 0x054: sw   x10,68(x0)
        P(3, 22,32'h05C00F13);   // 0x058: addi x30,x0,92
        P(3, 23,32'h000F2303);   // 0x05C: lw   x6,0(x30)
        P(3, 24,32'h0073E4B3);   // 0x060: or   x9,x7,x7
        P(3, 25,32'h0054D1B3);   // 0x064: srl  x3,x9,x5
        P(3, 26,32'h02002003);   // 0x068: lw   x0,32(x0)
        P(3, 27,32'h00A3C863);   // 0x06C: blt  x7,x10,+16
        P(3, 28,32'h001404B3);   // 0x070: add  x9,x8,x1
        P(3, 29,32'h7FF3B493);   // 0x074: sltiu x9,x7,2047
        P(3, 30,32'h0E402A23);   // 0x078: sw   x4,244(x0)
        P(3, 31,32'h08800E13);   // 0x07C: addi x28,x0,136
        P(3, 32,32'h004E03E7);   // 0x080: jalr x7,4(x28)
        P(3, 33,32'h00A112B3);   // 0x084: sll  x5,x2,x10
        P(3, 34,32'h01F40093);   // 0x088: addi x1,x8,31
        P(3, 35,32'h5FBC4137);   // 0x08C: lui  x2,0x5FBC4
        P(3, 36,32'h8002E313);   // 0x090: ori  x6,x5,-2048
        P(3, 37,32'h40A283B3);   // 0x094: sub  x7,x5,x10
        P(3, 38,32'hFF84C113);   // 0x098: xori x2,x9,-8
        P(3, 39,32'h00300E93);   // 0x09C: addi x29,x0,3
        P(3, 40,32'h0042F333);   // 0x0A0: and  x6,x5,x4
        P(3, 41,32'hFFFE8E93);   // 0x0A4: addi x29,x29,-1
        P(3, 42,32'hFE0E9CE3);   // 0x0A8: bne  x29,x0,-8
        P(3, 43,32'h80030013);   // 0x0AC: addi x0,x6,-2048
        P(3, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(3, 1,32'h00000001);
        E(3, 2,32'h00000007);
        E(3, 3,32'h00000007);
        E(3, 4,32'h00000054);
        E(3, 5,32'hAB781A1D);
        E(3, 6,32'h00000014);
        E(3, 7,32'hAB781A1D);
        E(3, 8,32'hAD61290E);
        E(3, 9,32'hFFFFFFFF);
        E(3,28,32'h00000088);
        W(3,32,32'hCEE9A8D4);
        X(3,  0,1'b1,32'h080,32'hCEE9A8D4);
        X(3,  1,1'b0,32'h020,32'h00000000);
        // ---------- [4] random_seed_4 ----------
        pname[4] = "random_seed_4"; halt_pc_t[4] = 32'hB0; ntx_t[4] = 1;
        P(4,  0,32'hD79DA0B7);   // 0x000: lui  x1,0xD79DA
        P(4,  1,32'hB6708093);   // 0x004: addi x1,x1,-1177
        P(4,  2,32'h6028D137);   // 0x008: lui  x2,0x6028D
        P(4,  3,32'hEB510113);   // 0x00C: addi x2,x2,-331
        P(4,  4,32'hAEDE91B7);   // 0x010: lui  x3,0xAEDE9
        P(4,  5,32'h9F118193);   // 0x014: addi x3,x3,-1551
        P(4,  6,32'h4D425237);   // 0x018: lui  x4,0x4D425
        P(4,  7,32'h3D320213);   // 0x01C: addi x4,x4,979
        P(4,  8,32'h232CD2B7);   // 0x020: lui  x5,0x232CD
        P(4,  9,32'hF8C28293);   // 0x024: addi x5,x5,-116
        P(4, 10,32'h03313337);   // 0x028: lui  x6,0x3313
        P(4, 11,32'hC9530313);   // 0x02C: addi x6,x6,-875
        P(4, 12,32'h0DAB33B7);   // 0x030: lui  x7,0xDAB3
        P(4, 13,32'hC1638393);   // 0x034: addi x7,x7,-1002
        P(4, 14,32'h4E8C8437);   // 0x038: lui  x8,0x4E8C8
        P(4, 15,32'hAF840413);   // 0x03C: addi x8,x8,-1288
        P(4, 16,32'h05000E13);   // 0x040: addi x28,x0,80
        P(4, 17,32'h000E02E7);   // 0x044: jalr x5,0(x28)
        P(4, 18,32'h4092D0B3);   // 0x048: sra  x1,x5,x9
        P(4, 19,32'h00019093);   // 0x04C: slli x1,x3,-2048
        P(4, 20,32'h0083D663);   // 0x050: bge  x7,x8,+12
        P(4, 21,32'h00319433);   // 0x054: sll  x8,x3,x3
        P(4, 22,32'h0014E333);   // 0x058: or   x6,x9,x1
        P(4, 23,32'h00041663);   // 0x05C: bne  x8,x0,+12
        P(4, 24,32'h0053D413);   // 0x060: srli x8,x7,5
        P(4, 25,32'h00525293);   // 0x064: srli x5,x4,5
        P(4, 26,32'h4020D4B3);   // 0x068: sra  x9,x1,x2
        P(4, 27,32'h40938133);   // 0x06C: sub  x2,x7,x9
        P(4, 28,32'h08400E13);   // 0x070: addi x28,x0,132
        P(4, 29,32'h000E0467);   // 0x074: jalr x8,0(x28)
        P(4, 30,32'h01F20513);   // 0x078: addi x10,x4,31
        P(4, 31,32'h24044013);   // 0x07C: xori x0,x8,576
        P(4, 32,32'h01002203);   // 0x080: lw   x4,16(x0)
        P(4, 33,32'h00000013);   // 0x084: nop
        P(4, 34,32'h00A54663);   // 0x088: blt  x10,x10,+12
        P(4, 35,32'hFFF48013);   // 0x08C: addi x0,x9,-1
        P(4, 36,32'h01829393);   // 0x090: slli x7,x5,-8
        P(4, 37,32'h004492B3);   // 0x094: sll  x5,x9,x4
        P(4, 38,32'h00430463);   // 0x098: beq  x6,x4,+8
        P(4, 39,32'h403481B3);   // 0x09C: sub  x3,x9,x3
        P(4, 40,32'h0A400E13);   // 0x0A0: addi x28,x0,164
        P(4, 41,32'h004E04E7);   // 0x0A4: jalr x9,4(x28)
        P(4, 42,32'h4002D213);   // 0x0A8: srai x4,x5,-2048
        P(4, 43,32'h07802483);   // 0x0AC: lw   x9,120(x0)
        P(4, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(4, 1,32'hD79D9B67);
        E(4, 2,32'h0DAB2D5A);
        E(4, 3,32'h512174CB);
        E(4, 4,32'hF5E00000);
        E(4, 5,32'hF5E00000);
        E(4, 6,32'hD79D9B67);
        E(4, 7,32'h48000000);
        E(4, 8,32'h00000078);
        E(4, 9,32'hE8FE2F3A);
        E(4,28,32'h000000A4);
        X(4,  0,1'b0,32'h078,32'h00000000);
        // ---------- [5] random_seed_5 ----------
        pname[5] = "random_seed_5"; halt_pc_t[5] = 32'hB0; ntx_t[5] = 4;
        P(5,  0,32'hF75A30B7);   // 0x000: lui  x1,0xF75A3
        P(5,  1,32'h4C508093);   // 0x004: addi x1,x1,1221
        P(5,  2,32'hD233F137);   // 0x008: lui  x2,0xD233F
        P(5,  3,32'h19D10113);   // 0x00C: addi x2,x2,413
        P(5,  4,32'hB70331B7);   // 0x010: lui  x3,0xB7033
        P(5,  5,32'hDB918193);   // 0x014: addi x3,x3,-583
        P(5,  6,32'hFA00C237);   // 0x018: lui  x4,0xFA00C
        P(5,  7,32'hBEC20213);   // 0x01C: addi x4,x4,-1044
        P(5,  8,32'hA5D412B7);   // 0x020: lui  x5,0xA5D41
        P(5,  9,32'h3C328293);   // 0x024: addi x5,x5,963
        P(5, 10,32'h6A171337);   // 0x028: lui  x6,0x6A171
        P(5, 11,32'h92E30313);   // 0x02C: addi x6,x6,-1746
        P(5, 12,32'h169273B7);   // 0x030: lui  x7,0x16927
        P(5, 13,32'h18038393);   // 0x034: addi x7,x7,384
        P(5, 14,32'h1C57B437);   // 0x038: lui  x8,0x1C57B
        P(5, 15,32'h2E240413);   // 0x03C: addi x8,x8,738
        P(5, 16,32'h08400F13);   // 0x040: addi x30,x0,132
        P(5, 17,32'h000F2103);   // 0x044: lw   x2,0(x30)
        P(5, 18,32'hC959D237);   // 0x048: lui  x4,0xC959D
        P(5, 19,32'h00000013);   // 0x04C: nop
        P(5, 20,32'h00400E93);   // 0x050: addi x29,x0,4
        P(5, 21,32'h00A3B2B3);   // 0x054: sltu x5,x7,x10
        P(5, 22,32'h4054D333);   // 0x058: sra  x6,x9,x5
        P(5, 23,32'h7FF48293);   // 0x05C: addi x5,x9,2047
        P(5, 24,32'hFFFE8E93);   // 0x060: addi x29,x29,-1
        P(5, 25,32'hFE0E98E3);   // 0x064: bne  x29,x0,-16
        P(5, 26,32'h07000E13);   // 0x068: addi x28,x0,112
        P(5, 27,32'h004E0467);   // 0x06C: jalr x8,4(x28)
        P(5, 28,32'h91943093);   // 0x070: sltiu x1,x8,-1767
        P(5, 29,32'h40825133);   // 0x074: sra  x2,x4,x8
        P(5, 30,32'h06002183);   // 0x078: lw   x3,96(x0)
        P(5, 31,32'h40945333);   // 0x07C: sra  x6,x8,x9
        P(5, 32,32'h00642133);   // 0x080: slt  x2,x8,x6
        P(5, 33,32'h41F25513);   // 0x084: srai x10,x4,2047
        P(5, 34,32'h00026663);   // 0x088: bltu x4,x0,+12
        P(5, 35,32'h00702C23);   // 0x08C: sw   x7,24(x0)
        P(5, 36,32'h03802083);   // 0x090: lw   x1,56(x0)
        P(5, 37,32'h7FF03093);   // 0x094: sltiu x1,x0,2047
        P(5, 38,32'h00200E93);   // 0x098: addi x29,x0,2
        P(5, 39,32'h00807333);   // 0x09C: and  x6,x0,x8
        P(5, 40,32'h0034B4B3);   // 0x0A0: sltu x9,x9,x3
        P(5, 41,32'hFFFE8E93);   // 0x0A4: addi x29,x29,-1
        P(5, 42,32'hFE0E9AE3);   // 0x0A8: bne  x29,x0,-12
        P(5, 43,32'h0012B313);   // 0x0AC: sltiu x6,x5,1
        P(5, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(5, 1,32'h00000001);
        E(5, 3,32'hE2FE25C8);
        E(5, 4,32'hC959D000);
        E(5, 5,32'h000007FF);
        E(5, 7,32'h16927180);
        E(5, 8,32'h00000070);
        E(5, 9,32'h00000001);
        E(5,10,32'hFFFFFFFF);
        E(5,28,32'h00000070);
        E(5,30,32'h00000084);
        W(5, 6,32'h16927180);
        X(5,  0,1'b0,32'h084,32'h00000000);
        X(5,  1,1'b0,32'h060,32'h00000000);
        X(5,  2,1'b1,32'h018,32'h16927180);
        X(5,  3,1'b0,32'h038,32'h00000000);
        // ---------- [6] random_seed_6 ----------
        pname[6] = "random_seed_6"; halt_pc_t[6] = 32'hB8; ntx_t[6] = 0;
        P(6,  0,32'hB17820B7);   // 0x000: lui  x1,0xB1782
        P(6,  1,32'h9C908093);   // 0x004: addi x1,x1,-1591
        P(6,  2,32'h75107137);   // 0x008: lui  x2,0x75107
        P(6,  3,32'h63310113);   // 0x00C: addi x2,x2,1587
        P(6,  4,32'h065841B7);   // 0x010: lui  x3,0x6584
        P(6,  5,32'hE9018193);   // 0x014: addi x3,x3,-368
        P(6,  6,32'hA520A237);   // 0x018: lui  x4,0xA520A
        P(6,  7,32'h80520213);   // 0x01C: addi x4,x4,-2043
        P(6,  8,32'h6B6002B7);   // 0x020: lui  x5,0x6B600
        P(6,  9,32'h1E328293);   // 0x024: addi x5,x5,483
        P(6, 10,32'h4D611337);   // 0x028: lui  x6,0x4D611
        P(6, 11,32'hA4130313);   // 0x02C: addi x6,x6,-1471
        P(6, 12,32'hCFC9A3B7);   // 0x030: lui  x7,0xCFC9A
        P(6, 13,32'h8F338393);   // 0x034: addi x7,x7,-1805
        P(6, 14,32'h9D706437);   // 0x038: lui  x8,0x9D706
        P(6, 15,32'h81340413);   // 0x03C: addi x8,x8,-2029
        P(6, 16,32'hFF810293);   // 0x040: addi x5,x2,-8
        P(6, 17,32'h00838433);   // 0x044: add  x8,x7,x8
        P(6, 18,32'h00A063B3);   // 0x048: or   x7,x0,x10
        P(6, 19,32'h00547863);   // 0x04C: bgeu x8,x5,+16
        P(6, 20,32'h0013A493);   // 0x050: slti x9,x7,1
        P(6, 21,32'h409100B3);   // 0x054: sub  x1,x2,x9
        P(6, 22,32'h00334533);   // 0x058: xor  x10,x6,x3
        P(6, 23,32'h408400B3);   // 0x05C: sub  x1,x8,x8
        P(6, 24,32'hA1F1F137);   // 0x060: lui  x2,0xA1F1F
        P(6, 25,32'h003443B3);   // 0x064: xor  x7,x8,x3
        P(6, 26,32'h00A57233);   // 0x068: and  x4,x10,x10
        P(6, 27,32'h0040C433);   // 0x06C: xor  x8,x1,x4
        P(6, 28,32'h0181D293);   // 0x070: srli x5,x3,-8
        P(6, 29,32'h0010B293);   // 0x074: sltiu x5,x1,1
        P(6, 30,32'h01F01493);   // 0x078: slli x9,x0,-1
        P(6, 31,32'h4090D333);   // 0x07C: sra  x6,x1,x9
        P(6, 32,32'h008003EF);   // 0x080: jal  x7,+8
        P(6, 33,32'h0A002203);   // 0x084: lw   x4,160(x0)
        P(6, 34,32'h400050B3);   // 0x088: sra  x1,x0,x0
        P(6, 35,32'h0A000E13);   // 0x08C: addi x28,x0,160
        P(6, 36,32'hFF8E0467);   // 0x090: jalr x8,-8(x28)
        P(6, 37,32'h00132433);   // 0x094: slt  x8,x6,x1
        P(6, 38,32'h2DDD0437);   // 0x098: lui  x8,0x2DDD0
        P(6, 39,32'h003421B3);   // 0x09C: slt  x3,x8,x3
        P(6, 40,32'h00200E93);   // 0x0A0: addi x29,x0,2
        P(6, 41,32'hFF82F313);   // 0x0A4: andi x6,x5,-8
        P(6, 42,32'h40600233);   // 0x0A8: sub  x4,x0,x6
        P(6, 43,32'h40725433);   // 0x0AC: sra  x8,x4,x7
        P(6, 44,32'hFFFE8E93);   // 0x0B0: addi x29,x29,-1
        P(6, 45,32'hFE0E98E3);   // 0x0B4: bne  x29,x0,-16
        P(6, 46,32'h00000063);   // 0x0B8: beq  x0,x0,0   (halt)
        E(6, 2,32'hA1F1F000);
        E(6, 5,32'h00000001);
        E(6, 7,32'h00000084);
        E(6,10,32'h4B3934D1);
        E(6,28,32'h000000A0);
        // ---------- [7] random_seed_7 ----------
        pname[7] = "random_seed_7"; halt_pc_t[7] = 32'hB0; ntx_t[7] = 4;
        P(7,  0,32'h107F60B7);   // 0x000: lui  x1,0x107F6
        P(7,  1,32'hD9108093);   // 0x004: addi x1,x1,-623
        P(7,  2,32'h9F61A137);   // 0x008: lui  x2,0x9F61A
        P(7,  3,32'hDAC10113);   // 0x00C: addi x2,x2,-596
        P(7,  4,32'h731021B7);   // 0x010: lui  x3,0x73102
        P(7,  5,32'h9D118193);   // 0x014: addi x3,x3,-1583
        P(7,  6,32'h6483A237);   // 0x018: lui  x4,0x6483A
        P(7,  7,32'h9B520213);   // 0x01C: addi x4,x4,-1611
        P(7,  8,32'hE48852B7);   // 0x020: lui  x5,0xE4885
        P(7,  9,32'h11128293);   // 0x024: addi x5,x5,273
        P(7, 10,32'h10BC1337);   // 0x028: lui  x6,0x10BC1
        P(7, 11,32'h91730313);   // 0x02C: addi x6,x6,-1769
        P(7, 12,32'hDF6063B7);   // 0x030: lui  x7,0xDF606
        P(7, 13,32'hE0838393);   // 0x034: addi x7,x7,-504
        P(7, 14,32'h7B8E2437);   // 0x038: lui  x8,0x7B8E2
        P(7, 15,32'hA4440413);   // 0x03C: addi x8,x8,-1468
        P(7, 16,32'h7FF28293);   // 0x040: addi x5,x5,2047
        P(7, 17,32'h00417333);   // 0x044: and  x6,x2,x4
        P(7, 18,32'h00000013);   // 0x048: nop
        P(7, 19,32'h7FF3A293);   // 0x04C: slti x5,x7,2047
        P(7, 20,32'h0041B3B3);   // 0x050: sltu x7,x3,x4
        P(7, 21,32'h00015213);   // 0x054: srli x4,x2,-2048
        P(7, 22,32'h0091C0B3);   // 0x058: xor  x1,x3,x9
        P(7, 23,32'h01B11293);   // 0x05C: slli x5,x2,-261
        P(7, 24,32'h07800E13);   // 0x060: addi x28,x0,120
        P(7, 25,32'hFF8E0267);   // 0x064: jalr x4,-8(x28)
        P(7, 26,32'h00014493);   // 0x068: xori x9,x2,0
        P(7, 27,32'h00557513);   // 0x06C: andi x10,x10,5
        P(7, 28,32'h8A02C413);   // 0x070: xori x8,x5,-1888
        P(7, 29,32'h00000013);   // 0x074: nop
        P(7, 30,32'hF0E08337);   // 0x078: lui  x6,0xF0E08
        P(7, 31,32'h00409663);   // 0x07C: bne  x1,x4,+12
        P(7, 32,32'h02802823);   // 0x080: sw   x8,48(x0)
        P(7, 33,32'h0002D3B3);   // 0x084: srl  x7,x5,x0
        P(7, 34,32'h04400F13);   // 0x088: addi x30,x0,68
        P(7, 35,32'h003F2023);   // 0x08C: sw   x3,0(x30)
        P(7, 36,32'h0F800F13);   // 0x090: addi x30,x0,248
        P(7, 37,32'h000F2103);   // 0x094: lw   x2,0(x30)
        P(7, 38,32'h41555213);   // 0x098: srai x4,x10,1909
        P(7, 39,32'h0C002283);   // 0x09C: lw   x5,192(x0)
        P(7, 40,32'h00929133);   // 0x0A0: sll  x2,x5,x9
        P(7, 41,32'h3B6CE237);   // 0x0A4: lui  x4,0x3B6CE
        P(7, 42,32'h0A800F13);   // 0x0A8: addi x30,x0,168
        P(7, 43,32'h001F2023);   // 0x0AC: sw   x1,0(x30)
        P(7, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(7, 1,32'h731019D1);
        E(7, 2,32'hFAFE4B90);
        E(7, 3,32'h731019D1);
        E(7, 4,32'h3B6CE000);
        E(7, 5,32'hFAFE4B90);
        E(7, 6,32'hF0E08000);
        E(7, 8,32'h9FFFF8A0);
        E(7,28,32'h00000078);
        E(7,30,32'h000000A8);
        W(7,17,32'h731019D1);
        W(7,42,32'h731019D1);
        X(7,  0,1'b1,32'h044,32'h731019D1);
        X(7,  1,1'b0,32'h0F8,32'h00000000);
        X(7,  2,1'b0,32'h0C0,32'h00000000);
        X(7,  3,1'b1,32'h0A8,32'h731019D1);
        // ---------- [8] random_seed_8 ----------
        pname[8] = "random_seed_8"; halt_pc_t[8] = 32'hB0; ntx_t[8] = 1;
        P(8,  0,32'hE3E440B7);   // 0x000: lui  x1,0xE3E44
        P(8,  1,32'h2E308093);   // 0x004: addi x1,x1,739
        P(8,  2,32'h296CF137);   // 0x008: lui  x2,0x296CF
        P(8,  3,32'hB4710113);   // 0x00C: addi x2,x2,-1209
        P(8,  4,32'h19C461B7);   // 0x010: lui  x3,0x19C46
        P(8,  5,32'hC8818193);   // 0x014: addi x3,x3,-888
        P(8,  6,32'h39ACE237);   // 0x018: lui  x4,0x39ACE
        P(8,  7,32'h30820213);   // 0x01C: addi x4,x4,776
        P(8,  8,32'h05D342B7);   // 0x020: lui  x5,0x5D34
        P(8,  9,32'h27D28293);   // 0x024: addi x5,x5,637
        P(8, 10,32'h84088337);   // 0x028: lui  x6,0x84088
        P(8, 11,32'hF1C30313);   // 0x02C: addi x6,x6,-228
        P(8, 12,32'hF86933B7);   // 0x030: lui  x7,0xF8693
        P(8, 13,32'hCB238393);   // 0x034: addi x7,x7,-846
        P(8, 14,32'h14CFE437);   // 0x038: lui  x8,0x14CFE
        P(8, 15,32'hEF740413);   // 0x03C: addi x8,x8,-265
        P(8, 16,32'h002323B3);   // 0x040: slt  x7,x6,x2
        P(8, 17,32'h72A4E1B7);   // 0x044: lui  x3,0x72A4E
        P(8, 18,32'h80032293);   // 0x048: slti x5,x6,-2048
        P(8, 19,32'h0080046F);   // 0x04C: jal  x8,+8
        P(8, 20,32'h01F37513);   // 0x050: andi x10,x6,31
        P(8, 21,32'h0B400F13);   // 0x054: addi x30,x0,180
        P(8, 22,32'h008F2023);   // 0x058: sw   x8,0(x30)
        P(8, 23,32'h408352B3);   // 0x05C: sra  x5,x6,x8
        P(8, 24,32'h0100046F);   // 0x060: jal  x8,+16
        P(8, 25,32'h00140493);   // 0x064: addi x9,x8,1
        P(8, 26,32'h008184B3);   // 0x068: add  x9,x3,x8
        P(8, 27,32'h0011C193);   // 0x06C: xori x3,x3,1
        P(8, 28,32'h00C0026F);   // 0x070: jal  x4,+12
        P(8, 29,32'h0070E1B3);   // 0x074: or   x3,x1,x7
        P(8, 30,32'h04802383);   // 0x078: lw   x7,72(x0)
        P(8, 31,32'h00C000EF);   // 0x07C: jal  x1,+12
        P(8, 32,32'h0A802623);   // 0x080: sw   x8,172(x0)
        P(8, 33,32'h07C02383);   // 0x084: lw   x7,124(x0)
        P(8, 34,32'h4074D1B3);   // 0x088: sra  x3,x9,x7
        P(8, 35,32'h0041B433);   // 0x08C: sltu x8,x3,x4
        P(8, 36,32'h4001D493);   // 0x090: srai x9,x3,0
        P(8, 37,32'h0040016F);   // 0x094: jal  x2,+4
        P(8, 38,32'h0B000E13);   // 0x098: addi x28,x0,176
        P(8, 39,32'hFF8E0467);   // 0x09C: jalr x8,-8(x28)
        P(8, 40,32'h08202823);   // 0x0A0: sw   x2,144(x0)
        P(8, 41,32'h00A3B533);   // 0x0A4: sltu x10,x7,x10
        P(8, 42,32'h00000013);   // 0x0A8: nop
        P(8, 43,32'h01F48393);   // 0x0AC: addi x7,x9,31
        P(8, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(8, 1,32'h00000080);
        E(8, 2,32'h00000098);
        E(8, 4,32'h00000074);
        E(8, 5,32'hFFFF8408);
        E(8, 6,32'h84087F1C);
        E(8, 7,32'h0000001F);
        E(8, 8,32'h000000A0);
        E(8,28,32'h000000B0);
        E(8,30,32'h000000B4);
        W(8,45,32'h00000050);
        X(8,  0,1'b1,32'h0B4,32'h00000050);
        // ---------- [9] random_seed_9 ----------
        pname[9] = "random_seed_9"; halt_pc_t[9] = 32'hB0; ntx_t[9] = 3;
        P(9,  0,32'h5C4220B7);   // 0x000: lui  x1,0x5C422
        P(9,  1,32'h86108093);   // 0x004: addi x1,x1,-1951
        P(9,  2,32'hF9878137);   // 0x008: lui  x2,0xF9878
        P(9,  3,32'hA7B10113);   // 0x00C: addi x2,x2,-1413
        P(9,  4,32'hF4F8F1B7);   // 0x010: lui  x3,0xF4F8F
        P(9,  5,32'hD5B18193);   // 0x014: addi x3,x3,-677
        P(9,  6,32'h79EF4237);   // 0x018: lui  x4,0x79EF4
        P(9,  7,32'hED920213);   // 0x01C: addi x4,x4,-295
        P(9,  8,32'h8CC3F2B7);   // 0x020: lui  x5,0x8CC3F
        P(9,  9,32'hAD128293);   // 0x024: addi x5,x5,-1327
        P(9, 10,32'h102EE337);   // 0x028: lui  x6,0x102EE
        P(9, 11,32'hE8130313);   // 0x02C: addi x6,x6,-383
        P(9, 12,32'h647A83B7);   // 0x030: lui  x7,0x647A8
        P(9, 13,32'hA7E38393);   // 0x034: addi x7,x7,-1410
        P(9, 14,32'hFC04D437);   // 0x038: lui  x8,0xFC04D
        P(9, 15,32'hD2540413);   // 0x03C: addi x8,x8,-731
        P(9, 16,32'h03002483);   // 0x040: lw   x9,48(x0)
        P(9, 17,32'h00000013);   // 0x044: nop
        P(9, 18,32'h46AB5337);   // 0x048: lui  x6,0x46AB5
        P(9, 19,32'h00044193);   // 0x04C: xori x3,x8,0
        P(9, 20,32'h09802303);   // 0x050: lw   x6,152(x0)
        P(9, 21,32'h00023333);   // 0x054: sltu x6,x4,x0
        P(9, 22,32'hAEC711B7);   // 0x058: lui  x3,0xAEC71
        P(9, 23,32'h00114863);   // 0x05C: blt  x2,x1,+16
        P(9, 24,32'h07C02283);   // 0x060: lw   x5,124(x0)
        P(9, 25,32'hB4136493);   // 0x064: ori  x9,x6,-1215
        P(9, 26,32'h0053E0B3);   // 0x068: or   x1,x7,x5
        P(9, 27,32'h07C00E13);   // 0x06C: addi x28,x0,124
        P(9, 28,32'h000E01E7);   // 0x070: jalr x3,0(x28)
        P(9, 29,32'h00754533);   // 0x074: xor  x10,x10,x7
        P(9, 30,32'h003142B3);   // 0x078: xor  x5,x2,x3
        P(9, 31,32'h00802E23);   // 0x07C: sw   x8,28(x0)
        P(9, 32,32'h0084E0B3);   // 0x080: or   x1,x9,x8
        P(9, 33,32'h09C00E13);   // 0x084: addi x28,x0,156
        P(9, 34,32'hFF8E0367);   // 0x088: jalr x6,-8(x28)
        P(9, 35,32'h00802A23);   // 0x08C: sw   x8,20(x0)
        P(9, 36,32'h41F4D393);   // 0x090: srai x7,x9,31
        P(9, 37,32'h0B000E13);   // 0x094: addi x28,x0,176
        P(9, 38,32'hFF8E0267);   // 0x098: jalr x4,-8(x28)
        P(9, 39,32'h00A161B3);   // 0x09C: or   x3,x2,x10
        P(9, 40,32'h02002623);   // 0x0A0: sw   x0,44(x0)
        P(9, 41,32'h01002103);   // 0x0A4: lw   x2,16(x0)
        P(9, 42,32'h0B800E13);   // 0x0A8: addi x28,x0,184
        P(9, 43,32'hFF8E0467);   // 0x0AC: jalr x8,-8(x28)
        P(9, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(9, 1,32'hFEFEDFE5);
        E(9, 2,32'hF9877A7B);
        E(9, 3,32'h00000074);
        E(9, 4,32'h0000009C);
        E(9, 5,32'h8CC3EAD1);
        E(9, 6,32'h0000008C);
        E(9, 7,32'h647A7A7E);
        E(9, 8,32'h000000B0);
        E(9, 9,32'hD6FE12E4);
        E(9,28,32'h000000B8);
        W(9, 7,32'hFC04CD25);
        X(9,  0,1'b0,32'h030,32'h00000000);
        X(9,  1,1'b0,32'h098,32'h00000000);
        X(9,  2,1'b1,32'h01C,32'hFC04CD25);
        // ---------- [10] random_seed_10 ----------
        pname[10] = "random_seed_10"; halt_pc_t[10] = 32'hC0; ntx_t[10] = 4;
        P(10,  0,32'h7E7450B7);   // 0x000: lui  x1,0x7E745
        P(10,  1,32'hAA908093);   // 0x004: addi x1,x1,-1367
        P(10,  2,32'hD2491137);   // 0x008: lui  x2,0xD2491
        P(10,  3,32'h5E510113);   // 0x00C: addi x2,x2,1509
        P(10,  4,32'hD30961B7);   // 0x010: lui  x3,0xD3096
        P(10,  5,32'hD4218193);   // 0x014: addi x3,x3,-702
        P(10,  6,32'h48F8D237);   // 0x018: lui  x4,0x48F8D
        P(10,  7,32'h5F920213);   // 0x01C: addi x4,x4,1529
        P(10,  8,32'h689CB2B7);   // 0x020: lui  x5,0x689CB
        P(10,  9,32'hB6B28293);   // 0x024: addi x5,x5,-1173
        P(10, 10,32'hB6597337);   // 0x028: lui  x6,0xB6597
        P(10, 11,32'h09B30313);   // 0x02C: addi x6,x6,155
        P(10, 12,32'h4AD313B7);   // 0x030: lui  x7,0x4AD31
        P(10, 13,32'h48A38393);   // 0x034: addi x7,x7,1162
        P(10, 14,32'hF4825437);   // 0x038: lui  x8,0xF4825
        P(10, 15,32'h3C940413);   // 0x03C: addi x8,x8,969
        P(10, 16,32'h00502223);   // 0x040: sw   x5,4(x0)
        P(10, 17,32'h008001EF);   // 0x044: jal  x3,+8
        P(10, 18,32'h7FF08113);   // 0x048: addi x2,x1,2047
        P(10, 19,32'h00400E93);   // 0x04C: addi x29,x0,4
        P(10, 20,32'h00A560B3);   // 0x050: or   x1,x10,x10
        P(10, 21,32'h00526113);   // 0x054: ori  x2,x4,5
        P(10, 22,32'hF9E36213);   // 0x058: ori  x4,x6,-98
        P(10, 23,32'hFFFE8E93);   // 0x05C: addi x29,x29,-1
        P(10, 24,32'hFE0E98E3);   // 0x060: bne  x29,x0,-16
        P(10, 25,32'h8000A393);   // 0x064: slti x7,x1,-2048
        P(10, 26,32'h00542033);   // 0x068: slt  x0,x8,x5
        P(10, 27,32'h006174B3);   // 0x06C: and  x9,x2,x6
        P(10, 28,32'h00000013);   // 0x070: nop
        P(10, 29,32'h08800E13);   // 0x074: addi x28,x0,136
        P(10, 30,32'hFF8E0167);   // 0x078: jalr x2,-8(x28)
        P(10, 31,32'h0E602C23);   // 0x07C: sw   x6,248(x0)
        P(10, 32,32'hFFF12013);   // 0x080: slti x0,x2,-1
        P(10, 33,32'h00056863);   // 0x084: bltu x10,x0,+16
        P(10, 34,32'h0E400F13);   // 0x088: addi x30,x0,228
        P(10, 35,32'h000F2203);   // 0x08C: lw   x4,0(x30)
        P(10, 36,32'h0044C533);   // 0x090: xor  x10,x9,x4
        P(10, 37,32'h001401B3);   // 0x094: add  x3,x8,x1
        P(10, 38,32'h0033F463);   // 0x098: bgeu x7,x3,+8
        P(10, 39,32'h0054B513);   // 0x09C: sltiu x10,x9,5
        P(10, 40,32'h01F2C513);   // 0x0A0: xori x10,x5,31
        P(10, 41,32'h0E002383);   // 0x0A4: lw   x7,224(x0)
        P(10, 42,32'h0100046F);   // 0x0A8: jal  x8,+16
        P(10, 43,32'h00149013);   // 0x0AC: slli x0,x9,1
        P(10, 44,32'h08800F13);   // 0x0B0: addi x30,x0,136
        P(10, 45,32'h000F2303);   // 0x0B4: lw   x6,0(x30)
        P(10, 46,32'h0C000F13);   // 0x0B8: addi x30,x0,192
        P(10, 47,32'h007F2023);   // 0x0BC: sw   x7,0(x30)
        P(10, 48,32'h00000063);   // 0x0C0: beq  x0,x0,0   (halt)
        E(10, 2,32'h0000007C);
        E(10, 3,32'hF48253C9);
        E(10, 4,32'h03FE59BB);
        E(10, 5,32'h689CAB6B);
        E(10, 6,32'hB659709B);
        E(10, 7,32'h02FE5828);
        E(10, 8,32'h000000AC);
        E(10, 9,32'hB659709B);
        E(10,10,32'h689CAB74);
        E(10,28,32'h00000088);
        E(10,30,32'h000000C0);
        W(10, 1,32'h689CAB6B);
        W(10,48,32'h02FE5828);
        X(10,  0,1'b1,32'h004,32'h689CAB6B);
        X(10,  1,1'b0,32'h0E4,32'h00000000);
        X(10,  2,1'b0,32'h0E0,32'h00000000);
        X(10,  3,1'b1,32'h0C0,32'h02FE5828);
        // ---------- [11] random_seed_11 ----------
        pname[11] = "random_seed_11"; halt_pc_t[11] = 32'hB0; ntx_t[11] = 5;
        P(11,  0,32'hBBDD00B7);   // 0x000: lui  x1,0xBBDD0
        P(11,  1,32'h01D08093);   // 0x004: addi x1,x1,29
        P(11,  2,32'h0FC0D137);   // 0x008: lui  x2,0xFC0D
        P(11,  3,32'h54110113);   // 0x00C: addi x2,x2,1345
        P(11,  4,32'h5ADE61B7);   // 0x010: lui  x3,0x5ADE6
        P(11,  5,32'h62518193);   // 0x014: addi x3,x3,1573
        P(11,  6,32'hCC141237);   // 0x018: lui  x4,0xCC141
        P(11,  7,32'h62A20213);   // 0x01C: addi x4,x4,1578
        P(11,  8,32'h8419F2B7);   // 0x020: lui  x5,0x8419F
        P(11,  9,32'hDB528293);   // 0x024: addi x5,x5,-587
        P(11, 10,32'h3CC90337);   // 0x028: lui  x6,0x3CC90
        P(11, 11,32'h6E330313);   // 0x02C: addi x6,x6,1763
        P(11, 12,32'h97DD53B7);   // 0x030: lui  x7,0x97DD5
        P(11, 13,32'h42738393);   // 0x034: addi x7,x7,1063
        P(11, 14,32'h39D13437);   // 0x038: lui  x8,0x39D13
        P(11, 15,32'h33840413);   // 0x03C: addi x8,x8,824
        P(11, 16,32'h00147333);   // 0x040: and  x6,x8,x1
        P(11, 17,32'h04902823);   // 0x044: sw   x9,80(x0)
        P(11, 18,32'h03002283);   // 0x048: lw   x5,48(x0)
        P(11, 19,32'hFE67A1B7);   // 0x04C: lui  x3,0xFE67A
        P(11, 20,32'h00438463);   // 0x050: beq  x7,x4,+8
        P(11, 21,32'h00746033);   // 0x054: or   x0,x8,x7
        P(11, 22,32'h006191B3);   // 0x058: sll  x3,x3,x6
        P(11, 23,32'h004562B3);   // 0x05C: or   x5,x10,x4
        P(11, 24,32'h00126213);   // 0x060: ori  x4,x4,1
        P(11, 25,32'h008001EF);   // 0x064: jal  x3,+8
        P(11, 26,32'h01F36193);   // 0x068: ori  x3,x6,31
        P(11, 27,32'h00200E93);   // 0x06C: addi x29,x0,2
        P(11, 28,32'h40A10033);   // 0x070: sub  x0,x2,x10
        P(11, 29,32'h00A4A0B3);   // 0x074: slt  x1,x9,x10
        P(11, 30,32'hFFFE8E93);   // 0x078: addi x29,x29,-1
        P(11, 31,32'hFE0E9AE3);   // 0x07C: bne  x29,x0,-12
        P(11, 32,32'h0C402823);   // 0x080: sw   x4,208(x0)
        P(11, 33,32'h00304433);   // 0x084: xor  x8,x0,x3
        P(11, 34,32'h09400E13);   // 0x088: addi x28,x0,148
        P(11, 35,32'h000E0467);   // 0x08C: jalr x8,0(x28)
        P(11, 36,32'h01400F13);   // 0x090: addi x30,x0,20
        P(11, 37,32'h006F2023);   // 0x094: sw   x6,0(x30)
        P(11, 38,32'h40550333);   // 0x098: sub  x6,x10,x5
        P(11, 39,32'h00A563B3);   // 0x09C: or   x7,x10,x10
        P(11, 40,32'h01800F13);   // 0x0A0: addi x30,x0,24
        P(11, 41,32'h000F2303);   // 0x0A4: lw   x6,0(x30)
        P(11, 42,32'h00138493);   // 0x0A8: addi x9,x7,1
        P(11, 43,32'h0040056F);   // 0x0AC: jal  x10,+4
        P(11, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(11, 2,32'h0FC0D541);
        E(11, 3,32'h00000068);
        E(11, 4,32'hCC14162B);
        E(11, 5,32'hCC14162A);
        E(11, 6,32'hD0FE0972);
        E(11, 8,32'h00000090);
        E(11, 9,32'h00000001);
        E(11,10,32'h000000B0);
        E(11,28,32'h00000094);
        E(11,30,32'h00000018);
        W(11, 0,32'h39D10018);
        W(11,20,32'h00000000);
        W(11,52,32'hCC14162B);
        X(11,  0,1'b1,32'h050,32'h00000000);
        X(11,  1,1'b0,32'h030,32'h00000000);
        X(11,  2,1'b1,32'h0D0,32'hCC14162B);
        X(11,  3,1'b1,32'h000,32'h39D10018);
        X(11,  4,1'b0,32'h018,32'h00000000);
        // ---------- [12] random_seed_12 ----------
        pname[12] = "random_seed_12"; halt_pc_t[12] = 32'hB0; ntx_t[12] = 3;
        P(12,  0,32'hAD4CB0B7);   // 0x000: lui  x1,0xAD4CB
        P(12,  1,32'hD1208093);   // 0x004: addi x1,x1,-750
        P(12,  2,32'h4A255137);   // 0x008: lui  x2,0x4A255
        P(12,  3,32'h4E810113);   // 0x00C: addi x2,x2,1256
        P(12,  4,32'h6A9D61B7);   // 0x010: lui  x3,0x6A9D6
        P(12,  5,32'h8F318193);   // 0x014: addi x3,x3,-1805
        P(12,  6,32'hB0519237);   // 0x018: lui  x4,0xB0519
        P(12,  7,32'h03420213);   // 0x01C: addi x4,x4,52
        P(12,  8,32'hDD0142B7);   // 0x020: lui  x5,0xDD014
        P(12,  9,32'hE5928293);   // 0x024: addi x5,x5,-423
        P(12, 10,32'h4E452337);   // 0x028: lui  x6,0x4E452
        P(12, 11,32'h61630313);   // 0x02C: addi x6,x6,1558
        P(12, 12,32'hD4B643B7);   // 0x030: lui  x7,0xD4B64
        P(12, 13,32'h83638393);   // 0x034: addi x7,x7,-1994
        P(12, 14,32'hCC89B437);   // 0x038: lui  x8,0xCC89B
        P(12, 15,32'h68240413);   // 0x03C: addi x8,x8,1666
        P(12, 16,32'h00300E93);   // 0x040: addi x29,x0,3
        P(12, 17,32'h01F21193);   // 0x044: slli x3,x4,31
        P(12, 18,32'h4004D013);   // 0x048: srai x0,x9,-2048
        P(12, 19,32'h405081B3);   // 0x04C: sub  x3,x1,x5
        P(12, 20,32'hFFFE8E93);   // 0x050: addi x29,x29,-1
        P(12, 21,32'hFE0E98E3);   // 0x054: bne  x29,x0,-16
        P(12, 22,32'h00200E93);   // 0x058: addi x29,x0,2
        P(12, 23,32'h004361B3);   // 0x05C: or   x3,x6,x4
        P(12, 24,32'h009001B3);   // 0x060: add  x3,x0,x9
        P(12, 25,32'h2BB4C493);   // 0x064: xori x9,x9,699
        P(12, 26,32'hFFFE8E93);   // 0x068: addi x29,x29,-1
        P(12, 27,32'hFE0E98E3);   // 0x06C: bne  x29,x0,-16
        P(12, 28,32'h02902823);   // 0x070: sw   x9,48(x0)
        P(12, 29,32'h0051B213);   // 0x074: sltiu x4,x3,5
        P(12, 30,32'hFF848493);   // 0x078: addi x9,x9,-8
        P(12, 31,32'h0040006F);   // 0x07C: jal  x0,+4
        P(12, 32,32'h02400F13);   // 0x080: addi x30,x0,36
        P(12, 33,32'h000F2283);   // 0x084: lw   x5,0(x30)
        P(12, 34,32'h0051D663);   // 0x088: bge  x3,x5,+12
        P(12, 35,32'hD8B44293);   // 0x08C: xori x5,x8,-629
        P(12, 36,32'h06102823);   // 0x090: sw   x1,112(x0)
        P(12, 37,32'h05402183);   // 0x094: lw   x3,84(x0)
        P(12, 38,32'hF225A1B7);   // 0x098: lui  x3,0xF225A
        P(12, 39,32'h8002B413);   // 0x09C: sltiu x8,x5,-2048
        P(12, 40,32'h00025533);   // 0x0A0: srl  x10,x4,x0
        P(12, 41,32'h00011133);   // 0x0A4: sll  x2,x2,x0
        P(12, 42,32'h9BB844B7);   // 0x0A8: lui  x9,0x9BB84
        P(12, 43,32'h0040016F);   // 0x0AC: jal  x2,+4
        P(12, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(12, 1,32'hAD4CAD12);
        E(12, 2,32'h000000B0);
        E(12, 3,32'hF225A000);
        E(12, 5,32'hD3FE0E2B);
        E(12, 6,32'h4E452616);
        E(12, 7,32'hD4B63836);
        E(12, 8,32'h00000001);
        E(12, 9,32'h9BB84000);
        E(12,30,32'h00000024);
        W(12,12,32'h00000000);
        X(12,  0,1'b1,32'h030,32'h00000000);
        X(12,  1,1'b0,32'h024,32'h00000000);
        X(12,  2,1'b0,32'h054,32'h00000000);
        // ---------- [13] random_seed_13 ----------
        pname[13] = "random_seed_13"; halt_pc_t[13] = 32'hB0; ntx_t[13] = 3;
        P(13,  0,32'hFBD650B7);   // 0x000: lui  x1,0xFBD65
        P(13,  1,32'h02908093);   // 0x004: addi x1,x1,41
        P(13,  2,32'h5E008137);   // 0x008: lui  x2,0x5E008
        P(13,  3,32'h8DE10113);   // 0x00C: addi x2,x2,-1826
        P(13,  4,32'hC4D3B1B7);   // 0x010: lui  x3,0xC4D3B
        P(13,  5,32'h9C718193);   // 0x014: addi x3,x3,-1593
        P(13,  6,32'hC4F45237);   // 0x018: lui  x4,0xC4F45
        P(13,  7,32'hFDE20213);   // 0x01C: addi x4,x4,-34
        P(13,  8,32'h847702B7);   // 0x020: lui  x5,0x84770
        P(13,  9,32'h80B28293);   // 0x024: addi x5,x5,-2037
        P(13, 10,32'hA925D337);   // 0x028: lui  x6,0xA925D
        P(13, 11,32'hA6330313);   // 0x02C: addi x6,x6,-1437
        P(13, 12,32'hE46333B7);   // 0x030: lui  x7,0xE4633
        P(13, 13,32'h29238393);   // 0x034: addi x7,x7,658
        P(13, 14,32'h23BC3437);   // 0x038: lui  x8,0x23BC3
        P(13, 15,32'hEBA40413);   // 0x03C: addi x8,x8,-326
        P(13, 16,32'h01F03313);   // 0x040: sltiu x6,x0,31
        P(13, 17,32'h00400E93);   // 0x044: addi x29,x0,4
        P(13, 18,32'h007113B3);   // 0x048: sll  x7,x2,x7
        P(13, 19,32'hFFFE8E93);   // 0x04C: addi x29,x29,-1
        P(13, 20,32'hFE0E9CE3);   // 0x050: bne  x29,x0,-8
        P(13, 21,32'h000161B3);   // 0x054: or   x3,x2,x0
        P(13, 22,32'h00454663);   // 0x058: blt  x10,x4,+12
        P(13, 23,32'h08602823);   // 0x05C: sw   x6,144(x0)
        P(13, 24,32'h00536133);   // 0x060: or   x2,x6,x5
        P(13, 25,32'h400153B3);   // 0x064: sra  x7,x2,x0
        P(13, 26,32'h001331B3);   // 0x068: sltu x3,x6,x1
        P(13, 27,32'h5DE1B113);   // 0x06C: sltiu x2,x3,1502
        P(13, 28,32'h0022E663);   // 0x070: bltu x5,x2,+12
        P(13, 29,32'h0022C033);   // 0x074: xor  x0,x5,x2
        P(13, 30,32'h08802003);   // 0x078: lw   x0,136(x0)
        P(13, 31,32'h00200E93);   // 0x07C: addi x29,x0,2
        P(13, 32,32'h0003C533);   // 0x080: xor  x10,x7,x0
        P(13, 33,32'hFF820513);   // 0x084: addi x10,x4,-8
        P(13, 34,32'hFFFE8E93);   // 0x088: addi x29,x29,-1
        P(13, 35,32'hFE0E9AE3);   // 0x08C: bne  x29,x0,-12
        P(13, 36,32'h00126093);   // 0x090: ori  x1,x4,1
        P(13, 37,32'h0040D863);   // 0x094: bge  x1,x4,+16
        P(13, 38,32'h0090C033);   // 0x098: xor  x0,x1,x9
        P(13, 39,32'h00847433);   // 0x09C: and  x8,x8,x8
        P(13, 40,32'h0042B333);   // 0x0A0: sltu x6,x5,x4
        P(13, 41,32'h40330033);   // 0x0A4: sub  x0,x6,x3
        P(13, 42,32'h0C902A23);   // 0x0A8: sw   x9,212(x0)
        P(13, 43,32'h00118433);   // 0x0AC: add  x8,x3,x1
        P(13, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(13, 1,32'hC4F44FDF);
        E(13, 2,32'h00000001);
        E(13, 3,32'h00000001);
        E(13, 4,32'hC4F44FDE);
        E(13, 5,32'h8476F80B);
        E(13, 6,32'h00000001);
        E(13, 7,32'h8476F80B);
        E(13, 8,32'hC4F44FE0);
        E(13,10,32'hC4F44FD6);
        W(13,36,32'h00000001);
        W(13,53,32'h00000000);
        X(13,  0,1'b1,32'h090,32'h00000001);
        X(13,  1,1'b0,32'h088,32'h00000000);
        X(13,  2,1'b1,32'h0D4,32'h00000000);
        // ---------- [14] random_seed_14 ----------
        pname[14] = "random_seed_14"; halt_pc_t[14] = 32'hB8; ntx_t[14] = 5;
        P(14,  0,32'h02EB50B7);   // 0x000: lui  x1,0x2EB5
        P(14,  1,32'hFA808093);   // 0x004: addi x1,x1,-88
        P(14,  2,32'h820F4137);   // 0x008: lui  x2,0x820F4
        P(14,  3,32'h91D10113);   // 0x00C: addi x2,x2,-1763
        P(14,  4,32'hD82FA1B7);   // 0x010: lui  x3,0xD82FA
        P(14,  5,32'h5BE18193);   // 0x014: addi x3,x3,1470
        P(14,  6,32'h58C9A237);   // 0x018: lui  x4,0x58C9A
        P(14,  7,32'h6EF20213);   // 0x01C: addi x4,x4,1775
        P(14,  8,32'hFAC542B7);   // 0x020: lui  x5,0xFAC54
        P(14,  9,32'h00628293);   // 0x024: addi x5,x5,6
        P(14, 10,32'hD5802337);   // 0x028: lui  x6,0xD5802
        P(14, 11,32'h70630313);   // 0x02C: addi x6,x6,1798
        P(14, 12,32'h348AA3B7);   // 0x030: lui  x7,0x348AA
        P(14, 13,32'h82C38393);   // 0x034: addi x7,x7,-2004
        P(14, 14,32'h6E3A1437);   // 0x038: lui  x8,0x6E3A1
        P(14, 15,32'hCBC40413);   // 0x03C: addi x8,x8,-836
        P(14, 16,32'h29827493);   // 0x040: andi x9,x4,664
        P(14, 17,32'h00803433);   // 0x044: sltu x8,x0,x8
        P(14, 18,32'h00A48333);   // 0x048: add  x6,x9,x10
        P(14, 19,32'h0054D493);   // 0x04C: srli x9,x9,5
        P(14, 20,32'h00125413);   // 0x050: srli x8,x4,1
        P(14, 21,32'h05800E13);   // 0x054: addi x28,x0,88
        P(14, 22,32'h004E0467);   // 0x058: jalr x8,4(x28)
        P(14, 23,32'h06400E13);   // 0x05C: addi x28,x0,100
        P(14, 24,32'h004E0567);   // 0x060: jalr x10,4(x28)
        P(14, 25,32'h00202423);   // 0x064: sw   x2,8(x0)
        P(14, 26,32'h00218033);   // 0x068: add  x0,x3,x2
        P(14, 27,32'h004004EF);   // 0x06C: jal  x9,+4
        P(14, 28,32'h41F35493);   // 0x070: srai x9,x6,-1
        P(14, 29,32'h00A18863);   // 0x074: beq  x3,x10,+16
        P(14, 30,32'h06802083);   // 0x078: lw   x1,104(x0)
        P(14, 31,32'h03C00F13);   // 0x07C: addi x30,x0,60
        P(14, 32,32'h002F2023);   // 0x080: sw   x2,0(x30)
        P(14, 33,32'h0D402383);   // 0x084: lw   x7,212(x0)
        P(14, 34,32'h00825133);   // 0x088: srl  x2,x4,x8
        P(14, 35,32'h45E3C213);   // 0x08C: xori x4,x7,1118
        P(14, 36,32'h0012C233);   // 0x090: xor  x4,x5,x1
        P(14, 37,32'h0080D663);   // 0x094: bge  x1,x8,+12
        P(14, 38,32'h03C02283);   // 0x098: lw   x5,60(x0)
        P(14, 39,32'h0FC00F13);   // 0x09C: addi x30,x0,252
        P(14, 40,32'h000F2003);   // 0x0A0: lw   x0,0(x30)
        P(14, 41,32'h00041113);   // 0x0A4: slli x2,x8,0
        P(14, 42,32'h00400E93);   // 0x0A8: addi x29,x0,4
        P(14, 43,32'hFFF3F113);   // 0x0AC: andi x2,x7,-1
        P(14, 44,32'hFFFE8E93);   // 0x0B0: addi x29,x29,-1
        P(14, 45,32'hFE0E9CE3);   // 0x0B4: bne  x29,x0,-8
        P(14, 46,32'h00000063);   // 0x0B8: beq  x0,x0,0   (halt)
        E(14, 1,32'hE4FE28EE);
        E(14, 2,32'hFFFE536F);
        E(14, 3,32'hD82FA5BE);
        E(14, 4,32'h1E3B68E8);
        E(14, 5,32'h820F391D);
        E(14, 6,32'h00000288);
        E(14, 7,32'hFFFE536F);
        E(14, 8,32'h0000005C);
        E(14,10,32'h00000064);
        E(14,28,32'h00000064);
        E(14,30,32'h000000FC);
        W(14,15,32'h820F391D);
        X(14,  0,1'b0,32'h068,32'h00000000);
        X(14,  1,1'b1,32'h03C,32'h820F391D);
        X(14,  2,1'b0,32'h0D4,32'h00000000);
        X(14,  3,1'b0,32'h03C,32'h00000000);
        X(14,  4,1'b0,32'h0FC,32'h00000000);
        // ---------- [15] random_seed_15 ----------
        pname[15] = "random_seed_15"; halt_pc_t[15] = 32'hB4; ntx_t[15] = 4;
        P(15,  0,32'h352000B7);   // 0x000: lui  x1,0x35200
        P(15,  1,32'h1A108093);   // 0x004: addi x1,x1,417
        P(15,  2,32'hF9247137);   // 0x008: lui  x2,0xF9247
        P(15,  3,32'h4D810113);   // 0x00C: addi x2,x2,1240
        P(15,  4,32'h8F0A51B7);   // 0x010: lui  x3,0x8F0A5
        P(15,  5,32'h5F718193);   // 0x014: addi x3,x3,1527
        P(15,  6,32'h9CF29237);   // 0x018: lui  x4,0x9CF29
        P(15,  7,32'h74C20213);   // 0x01C: addi x4,x4,1868
        P(15,  8,32'h04DDB2B7);   // 0x020: lui  x5,0x4DDB
        P(15,  9,32'hB8328293);   // 0x024: addi x5,x5,-1149
        P(15, 10,32'hD3117337);   // 0x028: lui  x6,0xD3117
        P(15, 11,32'h7DB30313);   // 0x02C: addi x6,x6,2011
        P(15, 12,32'hD29E13B7);   // 0x030: lui  x7,0xD29E1
        P(15, 13,32'h29038393);   // 0x034: addi x7,x7,656
        P(15, 14,32'h763E5437);   // 0x038: lui  x8,0x763E5
        P(15, 15,32'hF6B40413);   // 0x03C: addi x8,x8,-149
        P(15, 16,32'h00215533);   // 0x040: srl  x10,x2,x2
        P(15, 17,32'h405554B3);   // 0x044: sra  x9,x10,x5
        P(15, 18,32'h00309133);   // 0x048: sll  x2,x1,x3
        P(15, 19,32'h00400E93);   // 0x04C: addi x29,x0,4
        P(15, 20,32'h00420133);   // 0x050: add  x2,x4,x4
        P(15, 21,32'hFFFE8E93);   // 0x054: addi x29,x29,-1
        P(15, 22,32'hFE0E9CE3);   // 0x058: bne  x29,x0,-8
        P(15, 23,32'h00125413);   // 0x05C: srli x8,x4,1
        P(15, 24,32'h0091F333);   // 0x060: and  x6,x3,x9
        P(15, 25,32'h10C924B7);   // 0x064: lui  x9,0x10C92
        P(15, 26,32'h00126663);   // 0x068: bltu x4,x1,+12
        P(15, 27,32'h0A902423);   // 0x06C: sw   x9,168(x0)
        P(15, 28,32'h0D802183);   // 0x070: lw   x3,216(x0)
        P(15, 29,32'h8A6A11B7);   // 0x074: lui  x3,0x8A6A1
        P(15, 30,32'h004004EF);   // 0x078: jal  x9,+4
        P(15, 31,32'h0001C013);   // 0x07C: xori x0,x3,0
        P(15, 32,32'h00C0046F);   // 0x080: jal  x8,+12
        P(15, 33,32'h00802503);   // 0x084: lw   x10,8(x0)
        P(15, 34,32'h01F15013);   // 0x088: srli x0,x2,-1
        P(15, 35,32'h00300E93);   // 0x08C: addi x29,x0,3
        P(15, 36,32'h74C56293);   // 0x090: ori  x5,x10,1868
        P(15, 37,32'h00A10433);   // 0x094: add  x8,x2,x10
        P(15, 38,32'hC5632193);   // 0x098: slti x3,x6,-938
        P(15, 39,32'hFFFE8E93);   // 0x09C: addi x29,x29,-1
        P(15, 40,32'hFE0E98E3);   // 0x0A0: bne  x29,x0,-16
        P(15, 41,32'h00000013);   // 0x0A4: nop
        P(15, 42,32'h00A10663);   // 0x0A8: beq  x2,x10,+12
        P(15, 43,32'h06702C23);   // 0x0AC: sw   x7,120(x0)
        P(15, 44,32'h06202423);   // 0x0B0: sw   x2,104(x0)
        P(15, 45,32'h00000063);   // 0x0B4: beq  x0,x0,0   (halt)
        E(15, 1,32'h352001A1);
        E(15, 2,32'h39E52E98);
        E(15, 4,32'h9CF2974C);
        E(15, 5,32'h000007FD);
        E(15, 6,32'h00000017);
        E(15, 7,32'hD29E1290);
        E(15, 8,32'h39E52F91);
        E(15, 9,32'h0000007C);
        E(15,10,32'h000000F9);
        W(15,26,32'h39E52E98);
        W(15,30,32'hD29E1290);
        W(15,42,32'h10C92000);
        X(15,  0,1'b1,32'h0A8,32'h10C92000);
        X(15,  1,1'b0,32'h0D8,32'h00000000);
        X(15,  2,1'b1,32'h078,32'hD29E1290);
        X(15,  3,1'b1,32'h068,32'h39E52E98);
        // ---------- [16] random_seed_16 ----------
        pname[16] = "random_seed_16"; halt_pc_t[16] = 32'hC0; ntx_t[16] = 5;
        P(16,  0,32'hBACB70B7);   // 0x000: lui  x1,0xBACB7
        P(16,  1,32'h47E08093);   // 0x004: addi x1,x1,1150
        P(16,  2,32'hB2886137);   // 0x008: lui  x2,0xB2886
        P(16,  3,32'hD7810113);   // 0x00C: addi x2,x2,-648
        P(16,  4,32'h20B901B7);   // 0x010: lui  x3,0x20B90
        P(16,  5,32'h32718193);   // 0x014: addi x3,x3,807
        P(16,  6,32'hFC56B237);   // 0x018: lui  x4,0xFC56B
        P(16,  7,32'h91E20213);   // 0x01C: addi x4,x4,-1762
        P(16,  8,32'hEFE622B7);   // 0x020: lui  x5,0xEFE62
        P(16,  9,32'h74628293);   // 0x024: addi x5,x5,1862
        P(16, 10,32'hCA7C1337);   // 0x028: lui  x6,0xCA7C1
        P(16, 11,32'hD7B30313);   // 0x02C: addi x6,x6,-645
        P(16, 12,32'hFFA2E3B7);   // 0x030: lui  x7,0xFFA2E
        P(16, 13,32'hDC538393);   // 0x034: addi x7,x7,-571
        P(16, 14,32'h34C13437);   // 0x038: lui  x8,0x34C13
        P(16, 15,32'h09140413);   // 0x03C: addi x8,x8,145
        P(16, 16,32'h0042C333);   // 0x040: xor  x6,x5,x4
        P(16, 17,32'h0000C863);   // 0x044: blt  x1,x0,+16
        P(16, 18,32'h00633533);   // 0x048: sltu x10,x6,x6
        P(16, 19,32'h01F3E013);   // 0x04C: ori  x0,x7,31
        P(16, 20,32'h40325533);   // 0x050: sra  x10,x4,x3
        P(16, 21,32'hFF832393);   // 0x054: slti x7,x6,-8
        P(16, 22,32'h0DC00F13);   // 0x058: addi x30,x0,220
        P(16, 23,32'h008F2023);   // 0x05C: sw   x8,0(x30)
        P(16, 24,32'h00540213);   // 0x060: addi x4,x8,5
        P(16, 25,32'h00A40463);   // 0x064: beq  x8,x10,+8
        P(16, 26,32'h0C102423);   // 0x068: sw   x1,200(x0)
        P(16, 27,32'h00C0046F);   // 0x06C: jal  x8,+12
        P(16, 28,32'h0054B413);   // 0x070: sltiu x8,x9,5
        P(16, 29,32'h0A000F13);   // 0x074: addi x30,x0,160
        P(16, 30,32'h000F2403);   // 0x078: lw   x8,0(x30)
        P(16, 31,32'h00400E93);   // 0x07C: addi x29,x0,4
        P(16, 32,32'h00A564B3);   // 0x080: or   x9,x10,x10
        P(16, 33,32'h0013C113);   // 0x084: xori x2,x7,1
        P(16, 34,32'hFFFE8E93);   // 0x088: addi x29,x29,-1
        P(16, 35,32'hFE0E9AE3);   // 0x08C: bne  x29,x0,-12
        P(16, 36,32'h0004D863);   // 0x090: bge  x9,x0,+16
        P(16, 37,32'h40505333);   // 0x094: sra  x6,x0,x5
        P(16, 38,32'h04802023);   // 0x098: sw   x8,64(x0)
        P(16, 39,32'h0051F513);   // 0x09C: andi x10,x3,5
        P(16, 40,32'h0040026F);   // 0x0A0: jal  x4,+4
        P(16, 41,32'h004053B3);   // 0x0A4: srl  x7,x0,x4
        P(16, 42,32'h02202C23);   // 0x0A8: sw   x2,56(x0)
        P(16, 43,32'h0BC00E13);   // 0x0AC: addi x28,x0,188
        P(16, 44,32'h000E01E7);   // 0x0B0: jalr x3,0(x28)
        P(16, 45,32'h00000F13);   // 0x0B4: addi x30,x0,0
        P(16, 46,32'h000F2303);   // 0x0B8: lw   x6,0(x30)
        P(16, 47,32'h01402383);   // 0x0BC: lw   x7,20(x0)
        P(16, 48,32'h00000063);   // 0x0C0: beq  x0,x0,0   (halt)
        E(16, 1,32'hBACB747E);
        E(16, 2,32'h00000001);
        E(16, 3,32'h000000B4);
        E(16, 4,32'h000000A4);
        E(16, 5,32'hEFE62746);
        E(16, 6,32'h13B08E58);
        E(16, 7,32'hCFFE07DF);
        E(16, 8,32'h34C13091);
        E(16,28,32'h000000BC);
        E(16,30,32'h000000DC);
        W(16,14,32'h00000001);
        W(16,50,32'hBACB747E);
        W(16,55,32'h34C13091);
        X(16,  0,1'b1,32'h0DC,32'h34C13091);
        X(16,  1,1'b1,32'h0C8,32'hBACB747E);
        X(16,  2,1'b0,32'h0DC,32'h00000000);
        X(16,  3,1'b1,32'h038,32'h00000001);
        X(16,  4,1'b0,32'h014,32'h00000000);
        // ---------- [17] random_seed_17 ----------
        pname[17] = "random_seed_17"; halt_pc_t[17] = 32'hB0; ntx_t[17] = 4;
        P(17,  0,32'hF66F00B7);   // 0x000: lui  x1,0xF66F0
        P(17,  1,32'h5A908093);   // 0x004: addi x1,x1,1449
        P(17,  2,32'h61AD9137);   // 0x008: lui  x2,0x61AD9
        P(17,  3,32'hB0210113);   // 0x00C: addi x2,x2,-1278
        P(17,  4,32'hB4D301B7);   // 0x010: lui  x3,0xB4D30
        P(17,  5,32'h1FF18193);   // 0x014: addi x3,x3,511
        P(17,  6,32'h34213237);   // 0x018: lui  x4,0x34213
        P(17,  7,32'h15A20213);   // 0x01C: addi x4,x4,346
        P(17,  8,32'h8B4272B7);   // 0x020: lui  x5,0x8B427
        P(17,  9,32'h84E28293);   // 0x024: addi x5,x5,-1970
        P(17, 10,32'h91F7A337);   // 0x028: lui  x6,0x91F7A
        P(17, 11,32'h74930313);   // 0x02C: addi x6,x6,1865
        P(17, 12,32'hDD22F3B7);   // 0x030: lui  x7,0xDD22F
        P(17, 13,32'h75A38393);   // 0x034: addi x7,x7,1882
        P(17, 14,32'hAEA63437);   // 0x038: lui  x8,0xAEA63
        P(17, 15,32'h05C40413);   // 0x03C: addi x8,x8,92
        P(17, 16,32'h0EC02103);   // 0x040: lw   x2,236(x0)
        P(17, 17,32'h0091C663);   // 0x044: blt  x3,x9,+12
        P(17, 18,32'h03C00F13);   // 0x048: addi x30,x0,60
        P(17, 19,32'h000F2183);   // 0x04C: lw   x3,0(x30)
        P(17, 20,32'h0022D3B3);   // 0x050: srl  x7,x5,x2
        P(17, 21,32'h8D10E013);   // 0x054: ori  x0,x1,-1839
        P(17, 22,32'h0063E463);   // 0x058: bltu x7,x6,+8
        P(17, 23,32'h00310133);   // 0x05C: add  x2,x2,x3
        P(17, 24,32'h0FC00F13);   // 0x060: addi x30,x0,252
        P(17, 25,32'h000F2503);   // 0x064: lw   x10,0(x30)
        P(17, 26,32'h00531333);   // 0x068: sll  x6,x6,x5
        P(17, 27,32'h00906463);   // 0x06C: bltu x0,x9,+8
        P(17, 28,32'h0062E033);   // 0x070: or   x0,x5,x6
        P(17, 29,32'h0080A533);   // 0x074: slt  x10,x1,x8
        P(17, 30,32'h24C4F313);   // 0x078: andi x6,x9,588
        P(17, 31,32'h08800E13);   // 0x07C: addi x28,x0,136
        P(17, 32,32'h000E0267);   // 0x080: jalr x4,0(x28)
        P(17, 33,32'h40105413);   // 0x084: srai x8,x0,1
        P(17, 34,32'hFFF1A313);   // 0x088: slti x6,x3,-1
        P(17, 35,32'h03000F13);   // 0x08C: addi x30,x0,48
        P(17, 36,32'h000F2203);   // 0x090: lw   x4,0(x30)
        P(17, 37,32'h00318433);   // 0x094: add  x8,x3,x3
        P(17, 38,32'h00000013);   // 0x098: nop
        P(17, 39,32'h0074C463);   // 0x09C: blt  x9,x7,+8
        P(17, 40,32'h0010F113);   // 0x0A0: andi x2,x1,1
        P(17, 41,32'h008004EF);   // 0x0A4: jal  x9,+8
        P(17, 42,32'h02800F13);   // 0x0A8: addi x30,x0,40
        P(17, 43,32'h003F2023);   // 0x0AC: sw   x3,0(x30)
        P(17, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(17, 1,32'hF66F05A9);
        E(17, 2,32'h05FE5CE1);
        E(17, 3,32'hB4D301FF);
        E(17, 4,32'hD6FE12E4);
        E(17, 5,32'h8B42684E);
        E(17, 6,32'h00000001);
        E(17, 7,32'h45A13427);
        E(17, 8,32'h69A603FE);
        E(17, 9,32'h000000A8);
        E(17,28,32'h00000088);
        E(17,30,32'h00000030);
        W(17,12,32'hB4D301FF);
        X(17,  0,1'b0,32'h0EC,32'h00000000);
        X(17,  1,1'b0,32'h0FC,32'h00000000);
        X(17,  2,1'b0,32'h030,32'h00000000);
        X(17,  3,1'b1,32'h030,32'hB4D301FF);
        // ---------- [18] random_seed_18 ----------
        pname[18] = "random_seed_18"; halt_pc_t[18] = 32'hB4; ntx_t[18] = 2;
        P(18,  0,32'hC9B6D0B7);   // 0x000: lui  x1,0xC9B6D
        P(18,  1,32'h4A008093);   // 0x004: addi x1,x1,1184
        P(18,  2,32'h335EE137);   // 0x008: lui  x2,0x335EE
        P(18,  3,32'hF0F10113);   // 0x00C: addi x2,x2,-241
        P(18,  4,32'hA241A1B7);   // 0x010: lui  x3,0xA241A
        P(18,  5,32'hF0C18193);   // 0x014: addi x3,x3,-244
        P(18,  6,32'h5FAAD237);   // 0x018: lui  x4,0x5FAAD
        P(18,  7,32'h52720213);   // 0x01C: addi x4,x4,1319
        P(18,  8,32'h6ED2F2B7);   // 0x020: lui  x5,0x6ED2F
        P(18,  9,32'hB9F28293);   // 0x024: addi x5,x5,-1121
        P(18, 10,32'hC6B1C337);   // 0x028: lui  x6,0xC6B1C
        P(18, 11,32'hDA730313);   // 0x02C: addi x6,x6,-601
        P(18, 12,32'h4A0103B7);   // 0x030: lui  x7,0x4A010
        P(18, 13,32'h45438393);   // 0x034: addi x7,x7,1108
        P(18, 14,32'h1A86A437);   // 0x038: lui  x8,0x1A86A
        P(18, 15,32'h5BA40413);   // 0x03C: addi x8,x8,1466
        P(18, 16,32'h00000013);   // 0x040: nop
        P(18, 17,32'h00415663);   // 0x044: bge  x2,x4,+12
        P(18, 18,32'h8000F293);   // 0x048: andi x5,x1,-2048
        P(18, 19,32'h04202623);   // 0x04C: sw   x2,76(x0)
        P(18, 20,32'h00125033);   // 0x050: srl  x0,x4,x1
        P(18, 21,32'hFFF1B093);   // 0x054: sltiu x1,x3,-1
        P(18, 22,32'h40A0D233);   // 0x058: sra  x4,x1,x10
        P(18, 23,32'hFFF06093);   // 0x05C: ori  x1,x0,-1
        P(18, 24,32'h00400E93);   // 0x060: addi x29,x0,4
        P(18, 25,32'h00440533);   // 0x064: add  x10,x8,x4
        P(18, 26,32'h0072E333);   // 0x068: or   x6,x5,x7
        P(18, 27,32'h00236233);   // 0x06C: or   x4,x6,x2
        P(18, 28,32'hFFFE8E93);   // 0x070: addi x29,x29,-1
        P(18, 29,32'hFE0E98E3);   // 0x074: bne  x29,x0,-16
        P(18, 30,32'h80014013);   // 0x078: xori x0,x2,-2048
        P(18, 31,32'h0092E3B3);   // 0x07C: or   x7,x5,x9
        P(18, 32,32'h8CD8A437);   // 0x080: lui  x8,0x8CD8A
        P(18, 33,32'h7FF2E513);   // 0x084: ori  x10,x5,2047
        P(18, 34,32'h3C8E5037);   // 0x088: lui  x0,0x3C8E5
        P(18, 35,32'h7FF4F113);   // 0x08C: andi x2,x9,2047
        P(18, 36,32'h00146863);   // 0x090: bltu x8,x1,+16
        P(18, 37,32'h0003A013);   // 0x094: slti x0,x7,0
        P(18, 38,32'h0B000F13);   // 0x098: addi x30,x0,176
        P(18, 39,32'h000F2283);   // 0x09C: lw   x5,0(x30)
        P(18, 40,32'h05C02483);   // 0x0A0: lw   x9,92(x0)
        P(18, 41,32'h0BC00E13);   // 0x0A4: addi x28,x0,188
        P(18, 42,32'hFF8E03E7);   // 0x0A8: jalr x7,-8(x28)
        P(18, 43,32'h06902623);   // 0x0AC: sw   x9,108(x0)
        P(18, 44,32'h004021B3);   // 0x0B0: slt  x3,x0,x4
        P(18, 45,32'h00000063);   // 0x0B4: beq  x0,x0,0   (halt)
        E(18, 1,32'hFFFFFFFF);
        E(18, 3,32'hA2419F0C);
        E(18, 4,32'hFBFFDF5F);
        E(18, 5,32'hC9B6D000);
        E(18, 6,32'hCBB7D454);
        E(18, 7,32'h000000AC);
        E(18, 8,32'h8CD8A000);
        E(18, 9,32'hE1FE2435);
        E(18,10,32'hC9B6D7FF);
        E(18,28,32'h000000BC);
        W(18,19,32'h335EDF0F);
        X(18,  0,1'b1,32'h04C,32'h335EDF0F);
        X(18,  1,1'b0,32'h05C,32'h00000000);
        // ---------- [19] random_seed_19 ----------
        pname[19] = "random_seed_19"; halt_pc_t[19] = 32'hB4; ntx_t[19] = 7;
        P(19,  0,32'h118AD0B7);   // 0x000: lui  x1,0x118AD
        P(19,  1,32'h2A008093);   // 0x004: addi x1,x1,672
        P(19,  2,32'h6DA93137);   // 0x008: lui  x2,0x6DA93
        P(19,  3,32'hB3D10113);   // 0x00C: addi x2,x2,-1219
        P(19,  4,32'h7B0371B7);   // 0x010: lui  x3,0x7B037
        P(19,  5,32'h64A18193);   // 0x014: addi x3,x3,1610
        P(19,  6,32'h74D33237);   // 0x018: lui  x4,0x74D33
        P(19,  7,32'h16E20213);   // 0x01C: addi x4,x4,366
        P(19,  8,32'hC0B2F2B7);   // 0x020: lui  x5,0xC0B2F
        P(19,  9,32'h46128293);   // 0x024: addi x5,x5,1121
        P(19, 10,32'h92CE5337);   // 0x028: lui  x6,0x92CE5
        P(19, 11,32'h04F30313);   // 0x02C: addi x6,x6,79
        P(19, 12,32'h736B53B7);   // 0x030: lui  x7,0x736B5
        P(19, 13,32'h05A38393);   // 0x034: addi x7,x7,90
        P(19, 14,32'h35502437);   // 0x038: lui  x8,0x35502
        P(19, 15,32'h33340413);   // 0x03C: addi x8,x8,819
        P(19, 16,32'h05C02403);   // 0x040: lw   x8,92(x0)
        P(19, 17,32'h00815463);   // 0x044: bge  x2,x8,+8
        P(19, 18,32'h41F1D413);   // 0x048: srai x8,x3,2047
        P(19, 19,32'h01800F13);   // 0x04C: addi x30,x0,24
        P(19, 20,32'h000F2103);   // 0x050: lw   x2,0(x30)
        P(19, 21,32'h03402383);   // 0x054: lw   x7,52(x0)
        P(19, 22,32'h00524513);   // 0x058: xori x10,x4,5
        P(19, 23,32'h3F4DE4B7);   // 0x05C: lui  x9,0x3F4DE
        P(19, 24,32'h0B002403);   // 0x060: lw   x8,176(x0)
        P(19, 25,32'h00000863);   // 0x064: beq  x0,x0,+16
        P(19, 26,32'h005352B3);   // 0x068: srl  x5,x6,x5
        P(19, 27,32'h04002023);   // 0x06C: sw   x0,64(x0)
        P(19, 28,32'h008372B3);   // 0x070: and  x5,x6,x8
        P(19, 29,32'h00538413);   // 0x074: addi x8,x7,5
        P(19, 30,32'h00A27663);   // 0x078: bgeu x4,x10,+12
        P(19, 31,32'h00512133);   // 0x07C: slt  x2,x2,x5
        P(19, 32,32'hFFF30193);   // 0x080: addi x3,x6,-1
        P(19, 33,32'h09800E13);   // 0x084: addi x28,x0,152
        P(19, 34,32'h000E0267);   // 0x088: jalr x4,0(x28)
        P(19, 35,32'h0A400F13);   // 0x08C: addi x30,x0,164
        P(19, 36,32'h000F2283);   // 0x090: lw   x5,0(x30)
        P(19, 37,32'h0042C4B3);   // 0x094: xor  x9,x5,x4
        P(19, 38,32'h01F4D193);   // 0x098: srli x3,x9,31
        P(19, 39,32'h02302823);   // 0x09C: sw   x3,48(x0)
        P(19, 40,32'h00402023);   // 0x0A0: sw   x4,0(x0)
        P(19, 41,32'h08C02503);   // 0x0A4: lw   x10,140(x0)
        P(19, 42,32'h00C0036F);   // 0x0A8: jal  x6,+12
        P(19, 43,32'h00519333);   // 0x0AC: sll  x6,x3,x5
        P(19, 44,32'h05002003);   // 0x0B0: lw   x0,80(x0)
        P(19, 45,32'h00000063);   // 0x0B4: beq  x0,x0,0   (halt)
        E(19, 1,32'h118AD2A0);
        E(19, 2,32'hD0FE0972);
        E(19, 4,32'h0000008C);
        E(19, 5,32'hC0B2F461);
        E(19, 6,32'h000000AC);
        E(19, 7,32'hD7FE1477);
        E(19, 8,32'hD7FE147C);
        E(19, 9,32'h3F4DE000);
        E(19,10,32'hEDFE3719);
        E(19,28,32'h00000098);
        E(19,30,32'h00000018);
        W(19, 0,32'h0000008C);
        W(19,12,32'h00000000);
        X(19,  0,1'b0,32'h05C,32'h00000000);
        X(19,  1,1'b0,32'h018,32'h00000000);
        X(19,  2,1'b0,32'h034,32'h00000000);
        X(19,  3,1'b0,32'h0B0,32'h00000000);
        X(19,  4,1'b1,32'h030,32'h00000000);
        X(19,  5,1'b1,32'h000,32'h0000008C);
        X(19,  6,1'b0,32'h08C,32'h00000000);
        // ---------- [20] random_seed_20 ----------
        pname[20] = "random_seed_20"; halt_pc_t[20] = 32'hB4; ntx_t[20] = 1;
        P(20,  0,32'h39B3C0B7);   // 0x000: lui  x1,0x39B3C
        P(20,  1,32'h8C908093);   // 0x004: addi x1,x1,-1847
        P(20,  2,32'hEC9EF137);   // 0x008: lui  x2,0xEC9EF
        P(20,  3,32'h4F910113);   // 0x00C: addi x2,x2,1273
        P(20,  4,32'h5BFB61B7);   // 0x010: lui  x3,0x5BFB6
        P(20,  5,32'h17618193);   // 0x014: addi x3,x3,374
        P(20,  6,32'h5BCF7237);   // 0x018: lui  x4,0x5BCF7
        P(20,  7,32'h09F20213);   // 0x01C: addi x4,x4,159
        P(20,  8,32'hBAABF2B7);   // 0x020: lui  x5,0xBAABF
        P(20,  9,32'h54628293);   // 0x024: addi x5,x5,1350
        P(20, 10,32'h8D2F8337);   // 0x028: lui  x6,0x8D2F8
        P(20, 11,32'h1D330313);   // 0x02C: addi x6,x6,467
        P(20, 12,32'hD1A993B7);   // 0x030: lui  x7,0xD1A99
        P(20, 13,32'h98F38393);   // 0x034: addi x7,x7,-1649
        P(20, 14,32'hE5B6C437);   // 0x038: lui  x8,0xE5B6C
        P(20, 15,32'hC1240413);   // 0x03C: addi x8,x8,-1006
        P(20, 16,32'h0011B113);   // 0x040: sltiu x2,x3,1
        P(20, 17,32'h40140033);   // 0x044: sub  x0,x8,x1
        P(20, 18,32'h0031B133);   // 0x048: sltu x2,x3,x3
        P(20, 19,32'h00200E93);   // 0x04C: addi x29,x0,2
        P(20, 20,32'h004304B3);   // 0x050: add  x9,x6,x4
        P(20, 21,32'h7FF07193);   // 0x054: andi x3,x0,2047
        P(20, 22,32'hFFFE8E93);   // 0x058: addi x29,x29,-1
        P(20, 23,32'hFE0E9AE3);   // 0x05C: bne  x29,x0,-12
        P(20, 24,32'h00000013);   // 0x060: nop
        P(20, 25,32'h00400E93);   // 0x064: addi x29,x0,4
        P(20, 26,32'h41F2D293);   // 0x068: srai x5,x5,-1
        P(20, 27,32'h00557113);   // 0x06C: andi x2,x10,5
        P(20, 28,32'hFFFE8E93);   // 0x070: addi x29,x29,-1
        P(20, 29,32'hFE0E9AE3);   // 0x074: bne  x29,x0,-12
        P(20, 30,32'h41F55293);   // 0x078: srai x5,x10,31
        P(20, 31,32'h0091C4B3);   // 0x07C: xor  x9,x3,x9
        P(20, 32,32'h40055293);   // 0x080: srai x5,x10,-2048
        P(20, 33,32'h09000E13);   // 0x084: addi x28,x0,144
        P(20, 34,32'h000E0467);   // 0x088: jalr x8,0(x28)
        P(20, 35,32'h0013A513);   // 0x08C: slti x10,x7,1
        P(20, 36,32'h00150493);   // 0x090: addi x9,x10,1
        P(20, 37,32'h08802203);   // 0x094: lw   x4,136(x0)
        P(20, 38,32'h00A05233);   // 0x098: srl  x4,x0,x10
        P(20, 39,32'h00400E93);   // 0x09C: addi x29,x0,4
        P(20, 40,32'h0003E493);   // 0x0A0: ori  x9,x7,0
        P(20, 41,32'h0084D2B3);   // 0x0A4: srl  x5,x9,x8
        P(20, 42,32'h002053B3);   // 0x0A8: srl  x7,x0,x2
        P(20, 43,32'hFFFE8E93);   // 0x0AC: addi x29,x29,-1
        P(20, 44,32'hFE0E98E3);   // 0x0B0: bne  x29,x0,-16
        P(20, 45,32'h00000063);   // 0x0B4: beq  x0,x0,0   (halt)
        E(20, 1,32'h39B3B8C9);
        E(20, 6,32'h8D2F81D3);
        E(20, 8,32'h0000008C);
        E(20,28,32'h00000090);
        X(20,  0,1'b0,32'h088,32'h00000000);
        // ---------- [21] random_seed_21 ----------
        pname[21] = "random_seed_21"; halt_pc_t[21] = 32'hB0; ntx_t[21] = 5;
        P(21,  0,32'h5B47A0B7);   // 0x000: lui  x1,0x5B47A
        P(21,  1,32'hFDB08093);   // 0x004: addi x1,x1,-37
        P(21,  2,32'h810E8137);   // 0x008: lui  x2,0x810E8
        P(21,  3,32'h51310113);   // 0x00C: addi x2,x2,1299
        P(21,  4,32'hDC1A01B7);   // 0x010: lui  x3,0xDC1A0
        P(21,  5,32'h51618193);   // 0x014: addi x3,x3,1302
        P(21,  6,32'hAB3AA237);   // 0x018: lui  x4,0xAB3AA
        P(21,  7,32'hB7120213);   // 0x01C: addi x4,x4,-1167
        P(21,  8,32'h3524E2B7);   // 0x020: lui  x5,0x3524E
        P(21,  9,32'h69F28293);   // 0x024: addi x5,x5,1695
        P(21, 10,32'h83D93337);   // 0x028: lui  x6,0x83D93
        P(21, 11,32'hDC030313);   // 0x02C: addi x6,x6,-576
        P(21, 12,32'hD8E4A3B7);   // 0x030: lui  x7,0xD8E4A
        P(21, 13,32'h8A938393);   // 0x034: addi x7,x7,-1879
        P(21, 14,32'hA47CB437);   // 0x038: lui  x8,0xA47CB
        P(21, 15,32'h82F40413);   // 0x03C: addi x8,x8,-2001
        P(21, 16,32'h00137213);   // 0x040: andi x4,x6,1
        P(21, 17,32'h4010D3B3);   // 0x044: sra  x7,x1,x1
        P(21, 18,32'h37B7E437);   // 0x048: lui  x8,0x37B7E
        P(21, 19,32'h0001C233);   // 0x04C: xor  x4,x3,x0
        P(21, 20,32'h00745463);   // 0x050: bge  x8,x7,+8
        P(21, 21,32'h00137113);   // 0x054: andi x2,x6,1
        P(21, 22,32'h0012E3B3);   // 0x058: or   x7,x5,x1
        P(21, 23,32'h4EC3F113);   // 0x05C: andi x2,x7,1260
        P(21, 24,32'hB29004B7);   // 0x060: lui  x9,0xB2900
        P(21, 25,32'h00550493);   // 0x064: addi x9,x10,5
        P(21, 26,32'h00101133);   // 0x068: sll  x2,x0,x1
        P(21, 27,32'h00300E93);   // 0x06C: addi x29,x0,3
        P(21, 28,32'h00131213);   // 0x070: slli x4,x6,1
        P(21, 29,32'h40015193);   // 0x074: srai x3,x2,0
        P(21, 30,32'hFFF34513);   // 0x078: xori x10,x6,-1
        P(21, 31,32'hFFFE8E93);   // 0x07C: addi x29,x29,-1
        P(21, 32,32'hFE0E98E3);   // 0x080: bne  x29,x0,-16
        P(21, 33,32'h00509533);   // 0x084: sll  x10,x1,x5
        P(21, 34,32'h0014C213);   // 0x088: xori x4,x9,1
        P(21, 35,32'h0BC02503);   // 0x08C: lw   x10,188(x0)
        P(21, 36,32'h41F45293);   // 0x090: srai x5,x8,31
        P(21, 37,32'h00402183);   // 0x094: lw   x3,4(x0)
        P(21, 38,32'h9C8062B7);   // 0x098: lui  x5,0x9C806
        P(21, 39,32'h02102E23);   // 0x09C: sw   x1,60(x0)
        P(21, 40,32'h08402423);   // 0x0A0: sw   x4,136(x0)
        P(21, 41,32'h03C00F13);   // 0x0A4: addi x30,x0,60
        P(21, 42,32'h007F2023);   // 0x0A8: sw   x7,0(x30)
        P(21, 43,32'h00107433);   // 0x0AC: and  x8,x0,x1
        P(21, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(21, 1,32'h5B479FDB);
        E(21, 3,32'hCBFE0193);
        E(21, 4,32'h00000004);
        E(21, 5,32'h9C806000);
        E(21, 6,32'h83D92DC0);
        E(21, 7,32'h7F67FFDF);
        E(21, 9,32'h00000005);
        E(21,10,32'hF9FE49FD);
        E(21,30,32'h0000003C);
        W(21,15,32'h7F67FFDF);
        W(21,34,32'h00000004);
        X(21,  0,1'b0,32'h0BC,32'h00000000);
        X(21,  1,1'b0,32'h004,32'h00000000);
        X(21,  2,1'b1,32'h03C,32'h5B479FDB);
        X(21,  3,1'b1,32'h088,32'h00000004);
        X(21,  4,1'b1,32'h03C,32'h7F67FFDF);
        // ---------- [22] random_seed_22 ----------
        pname[22] = "random_seed_22"; halt_pc_t[22] = 32'hB0; ntx_t[22] = 6;
        P(22,  0,32'h43CCE0B7);   // 0x000: lui  x1,0x43CCE
        P(22,  1,32'h53008093);   // 0x004: addi x1,x1,1328
        P(22,  2,32'hB8E2F137);   // 0x008: lui  x2,0xB8E2F
        P(22,  3,32'hAC310113);   // 0x00C: addi x2,x2,-1341
        P(22,  4,32'hC84071B7);   // 0x010: lui  x3,0xC8407
        P(22,  5,32'hA2D18193);   // 0x014: addi x3,x3,-1491
        P(22,  6,32'hB4685237);   // 0x018: lui  x4,0xB4685
        P(22,  7,32'hF9820213);   // 0x01C: addi x4,x4,-104
        P(22,  8,32'hDD73A2B7);   // 0x020: lui  x5,0xDD73A
        P(22,  9,32'h9C028293);   // 0x024: addi x5,x5,-1600
        P(22, 10,32'h8C5C3337);   // 0x028: lui  x6,0x8C5C3
        P(22, 11,32'h77630313);   // 0x02C: addi x6,x6,1910
        P(22, 12,32'h8E8843B7);   // 0x030: lui  x7,0x8E884
        P(22, 13,32'h40138393);   // 0x034: addi x7,x7,1025
        P(22, 14,32'hA3162437);   // 0x038: lui  x8,0xA3162
        P(22, 15,32'hBF740413);   // 0x03C: addi x8,x8,-1033
        P(22, 16,32'h01F1D513);   // 0x040: srli x10,x3,-1
        P(22, 17,32'h0081F033);   // 0x044: and  x0,x3,x8
        P(22, 18,32'h0E202A23);   // 0x048: sw   x2,244(x0)
        P(22, 19,32'h00949863);   // 0x04C: bne  x9,x9,+16
        P(22, 20,32'h06802503);   // 0x050: lw   x10,104(x0)
        P(22, 21,32'h0A002823);   // 0x054: sw   x0,176(x0)
        P(22, 22,32'h0BC02183);   // 0x058: lw   x3,188(x0)
        P(22, 23,32'h00522113);   // 0x05C: slti x2,x4,5
        P(22, 24,32'h00205463);   // 0x060: bge  x0,x2,+8
        P(22, 25,32'h4042D2B3);   // 0x064: sra  x5,x5,x4
        P(22, 26,32'h010001EF);   // 0x068: jal  x3,+16
        P(22, 27,32'h0054B2B3);   // 0x06C: sltu x5,x9,x5
        P(22, 28,32'h0E002E23);   // 0x070: sw   x0,252(x0)
        P(22, 29,32'h01002383);   // 0x074: lw   x7,16(x0)
        P(22, 30,32'h00128193);   // 0x078: addi x3,x5,1
        P(22, 31,32'h00951433);   // 0x07C: sll  x8,x10,x9
        P(22, 32,32'h00A034B3);   // 0x080: sltu x9,x0,x10
        P(22, 33,32'h02A02A23);   // 0x084: sw   x10,52(x0)
        P(22, 34,32'hFFF26013);   // 0x088: ori  x0,x4,-1
        P(22, 35,32'hFFF08293);   // 0x08C: addi x5,x1,-1
        P(22, 36,32'h0022A533);   // 0x090: slt  x10,x5,x2
        P(22, 37,32'h0000C113);   // 0x094: xori x2,x1,0
        P(22, 38,32'h07C00F13);   // 0x098: addi x30,x0,124
        P(22, 39,32'h000F2083);   // 0x09C: lw   x1,0(x30)
        P(22, 40,32'h0B000E13);   // 0x0A0: addi x28,x0,176
        P(22, 41,32'h000E04E7);   // 0x0A4: jalr x9,0(x28)
        P(22, 42,32'h4071D433);   // 0x0A8: sra  x8,x3,x7
        P(22, 43,32'h7FF52193);   // 0x0AC: slti x3,x10,2047
        P(22, 44,32'h00000063);   // 0x0B0: beq  x0,x0,0   (halt)
        E(22, 1,32'hE9FE30CD);
        E(22, 2,32'h43CCE530);
        E(22, 3,32'hFFFFFFDE);
        E(22, 4,32'hB4684F98);
        E(22, 5,32'h43CCE52F);
        E(22, 6,32'h8C5C3776);
        E(22, 7,32'h8E884401);
        E(22, 8,32'hE4FE28EE);
        E(22, 9,32'h000000A8);
        E(22,28,32'h000000B0);
        E(22,30,32'h0000007C);
        W(22,13,32'hE4FE28EE);
        W(22,44,32'h00000000);
        W(22,61,32'hB8E2EAC3);
        X(22,  0,1'b1,32'h0F4,32'hB8E2EAC3);
        X(22,  1,1'b0,32'h068,32'h00000000);
        X(22,  2,1'b1,32'h0B0,32'h00000000);
        X(22,  3,1'b0,32'h0BC,32'h00000000);
        X(22,  4,1'b1,32'h034,32'hE4FE28EE);
        X(22,  5,1'b0,32'h07C,32'h00000000);
        // ---------- [23] random_seed_23 ----------
        pname[23] = "random_seed_23"; halt_pc_t[23] = 32'hB4; ntx_t[23] = 6;
        P(23,  0,32'hFA24D0B7);   // 0x000: lui  x1,0xFA24D
        P(23,  1,32'h67508093);   // 0x004: addi x1,x1,1653
        P(23,  2,32'hF4B9E137);   // 0x008: lui  x2,0xF4B9E
        P(23,  3,32'hC0610113);   // 0x00C: addi x2,x2,-1018
        P(23,  4,32'hD812A1B7);   // 0x010: lui  x3,0xD812A
        P(23,  5,32'h1F918193);   // 0x014: addi x3,x3,505
        P(23,  6,32'h01277237);   // 0x018: lui  x4,0x1277
        P(23,  7,32'h56D20213);   // 0x01C: addi x4,x4,1389
        P(23,  8,32'hB0E342B7);   // 0x020: lui  x5,0xB0E34
        P(23,  9,32'h38628293);   // 0x024: addi x5,x5,902
        P(23, 10,32'hBC279337);   // 0x028: lui  x6,0xBC279
        P(23, 11,32'h49930313);   // 0x02C: addi x6,x6,1177
        P(23, 12,32'hD46033B7);   // 0x030: lui  x7,0xD4603
        P(23, 13,32'h0D138393);   // 0x034: addi x7,x7,209
        P(23, 14,32'h21F08437);   // 0x038: lui  x8,0x21F08
        P(23, 15,32'h08740413);   // 0x03C: addi x8,x8,135
        P(23, 16,32'h02402A23);   // 0x040: sw   x4,52(x0)
        P(23, 17,32'h06800F13);   // 0x044: addi x30,x0,104
        P(23, 18,32'h000F2403);   // 0x048: lw   x8,0(x30)
        P(23, 19,32'h05C00E13);   // 0x04C: addi x28,x0,92
        P(23, 20,32'h000E0567);   // 0x050: jalr x10,0(x28)
        P(23, 21,32'h40548433);   // 0x054: sub  x8,x9,x5
        P(23, 22,32'h00754433);   // 0x058: xor  x8,x10,x7
        P(23, 23,32'h0053C093);   // 0x05C: xori x1,x7,5
        P(23, 24,32'h00400E93);   // 0x060: addi x29,x0,4
        P(23, 25,32'h0074D1B3);   // 0x064: srl  x3,x9,x7
        P(23, 26,32'h0091B433);   // 0x068: sltu x8,x3,x9
        P(23, 27,32'hFFFE8E93);   // 0x06C: addi x29,x29,-1
        P(23, 28,32'hFE0E9AE3);   // 0x070: bne  x29,x0,-12
        P(23, 29,32'h00437333);   // 0x074: and  x6,x6,x4
        P(23, 30,32'h00828463);   // 0x078: beq  x5,x8,+8
        P(23, 31,32'h0E002383);   // 0x07C: lw   x7,224(x0)
        P(23, 32,32'h08400E13);   // 0x080: addi x28,x0,132
        P(23, 33,32'h004E03E7);   // 0x084: jalr x7,4(x28)
        P(23, 34,32'h40A48033);   // 0x088: sub  x0,x9,x10
        P(23, 35,32'h00048533);   // 0x08C: add  x10,x9,x0
        P(23, 36,32'h06902423);   // 0x090: sw   x9,104(x0)
        P(23, 37,32'h04000F13);   // 0x094: addi x30,x0,64
        P(23, 38,32'h000F2203);   // 0x098: lw   x4,0(x30)
        P(23, 39,32'h00015493);   // 0x09C: srli x9,x2,0
        P(23, 40,32'h0050F663);   // 0x0A0: bgeu x1,x5,+12
        P(23, 41,32'h0064F0B3);   // 0x0A4: and  x1,x9,x6
        P(23, 42,32'h0001D013);   // 0x0A8: srli x0,x3,-2048
        P(23, 43,32'h0E800F13);   // 0x0AC: addi x30,x0,232
        P(23, 44,32'h000F2283);   // 0x0B0: lw   x5,0(x30)
        P(23, 45,32'h00000063);   // 0x0B4: beq  x0,x0,0   (halt)
        E(23, 1,32'hD46030D4);
        E(23, 2,32'hF4B9DC06);
        E(23, 4,32'hDAFE1930);
        E(23, 5,32'h04FE5B4E);
        E(23, 6,32'h00271409);
        E(23, 7,32'h00000088);
        E(23, 9,32'hF4B9DC06);
        E(23,28,32'h00000084);
        E(23,30,32'h000000E8);
        W(23,13,32'h0127756D);
        W(23,26,32'h00000000);
        X(23,  0,1'b1,32'h034,32'h0127756D);
        X(23,  1,1'b0,32'h068,32'h00000000);
        X(23,  2,1'b0,32'h0E0,32'h00000000);
        X(23,  3,1'b1,32'h068,32'h00000000);
        X(23,  4,1'b0,32'h040,32'h00000000);
        X(23,  5,1'b0,32'h0E8,32'h00000000);

        for (ti = 0; ti < NT; ti = ti + 1)
            for (mi = 0; mi < 3; mi = mi + 1)
                run_case(ti, mi);

        $display("==============================");
        if (errors == 0) $display("CORE RANDOM TEST PASSED  (%0d chuong trinh x 3 mode)", NT);
        else             $display("CORE RANDOM TEST FAILED  (%0d loi)", errors);
        $display("==============================");
        $finish;
    end

endmodule
