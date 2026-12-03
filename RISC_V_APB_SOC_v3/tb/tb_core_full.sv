`timescale 1ns/1ps

// =====================================================================
// CORE FULL TEST  (core PIPELINE 5 tang, chi test riscv_core - khong co APB/SoC)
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
module tb_core_full;

    localparam integer NT    = 8;     // so chuong trinh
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

        // ---------- [0] forward_alu  (EX/MEM va MEM/WB forwarding) ----------
        pname[0] = "forward_alu"; halt_pc_t[0] = 32'h38; ntx_t[0] = 0;
        P(0,  0,32'h00500093);   // 0x000: addi x1,x0,5
        P(0,  1,32'h00308113);   // 0x004: addi x2,x1,3
        P(0,  2,32'h001101B3);   // 0x008: add  x3,x2,x1
        P(0,  3,32'h40218233);   // 0x00C: sub  x4,x3,x2
        P(0,  4,32'h003242B3);   // 0x010: xor  x5,x4,x3
        P(0,  5,32'h0042E333);   // 0x014: or   x6,x5,x4
        P(0,  6,32'h005373B3);   // 0x018: and  x7,x6,x5
        P(0,  7,32'h00740433);   // 0x01C: add  x8,x8,x7
        P(0,  8,32'h001394B3);   // 0x020: sll  x9,x7,x1
        P(0,  9,32'h4024D533);   // 0x024: sra  x10,x9,x2
        P(0, 10,32'hFFF50593);   // 0x028: addi x11,x10,-1
        P(0, 11,32'h00B58633);   // 0x02C: add  x12,x11,x11
        P(0, 12,32'h00C60633);   // 0x030: add  x12,x12,x12
        P(0, 13,32'h40C606B3);   // 0x034: sub  x13,x12,x12
        P(0, 14,32'h00000063);   // 0x038: beq  x0,x0,0   (halt)
        E(0, 1,32'h00000005);
        E(0, 2,32'h00000008);
        E(0, 3,32'h0000000D);
        E(0, 4,32'h00000005);
        E(0, 5,32'h00000008);
        E(0, 6,32'h0000000D);
        E(0, 7,32'h00000008);
        E(0, 8,32'h00000008);
        E(0, 9,32'h00000100);
        E(0,10,32'h00000001);
        // ---------- [1] load_use  (lw roi dung ngay, store data = ket qua lw, bne ngay sau lw) ----------
        pname[1] = "load_use"; halt_pc_t[1] = 32'h54; ntx_t[1] = 10;
        P(1,  0,32'h00002083);   // 0x000: lw   x1,0(x0)
        P(1,  1,32'h00108133);   // 0x004: add  x2,x1,x1
        P(1,  2,32'h00402183);   // 0x008: lw   x3,4(x0)
        P(1,  3,32'h00000013);   // 0x00C: nop
        P(1,  4,32'h00118233);   // 0x010: add  x4,x3,x1
        P(1,  5,32'h00802283);   // 0x014: lw   x5,8(x0)
        P(1,  6,32'h00502823);   // 0x018: sw   x5,16(x0)
        P(1,  7,32'h01002303);   // 0x01C: lw   x6,16(x0)
        P(1,  8,32'h00130393);   // 0x020: addi x7,x6,1
        P(1,  9,32'h00702A23);   // 0x024: sw   x7,20(x0)
        P(1, 10,32'h01402403);   // 0x028: lw   x8,20(x0)
        P(1, 11,32'h04000493);   // 0x02C: addi x9,x0,64
        P(1, 12,32'h00902C23);   // 0x030: sw   x9,24(x0)
        P(1, 13,32'h01802503);   // 0x034: lw   x10,24(x0)
        P(1, 14,32'h00051463);   // 0x038: bne  x10,x0,+8
        P(1, 15,32'h00100593);   // 0x03C: addi x11,x0,1
        P(1, 16,32'h00200613);   // 0x040: addi x12,x0,2
        P(1, 17,32'h01C02683);   // 0x044: lw   x13,28(x0)
        P(1, 18,32'h00D68463);   // 0x048: beq  x13,x13,+8
        P(1, 19,32'h00300713);   // 0x04C: addi x14,x0,3
        P(1, 20,32'h00400793);   // 0x050: addi x15,x0,4
        P(1, 21,32'h00000063);   // 0x054: beq  x0,x0,0   (halt)
        E(1, 1,32'hCAFE0000);
        E(1, 2,32'h95FC0000);
        E(1, 3,32'hCBFE0193);
        E(1, 4,32'h96FC0193);
        E(1, 5,32'hCCFE0326);
        E(1, 6,32'hCCFE0326);
        E(1, 7,32'hCCFE0327);
        E(1, 8,32'hCCFE0327);
        E(1, 9,32'h00000040);
        E(1,10,32'h00000040);
        E(1,12,32'h00000002);
        E(1,13,32'hD1FE0B05);
        E(1,15,32'h00000004);
        W(1, 4,32'hCCFE0326);
        W(1, 5,32'hCCFE0327);
        W(1, 6,32'h00000040);
        X(1,  0,1'b0,32'h000,32'h00000000);
        X(1,  1,1'b0,32'h004,32'h00000000);
        X(1,  2,1'b0,32'h008,32'h00000000);
        X(1,  3,1'b1,32'h010,32'hCCFE0326);
        X(1,  4,1'b0,32'h010,32'h00000000);
        X(1,  5,1'b1,32'h014,32'hCCFE0327);
        X(1,  6,1'b0,32'h014,32'h00000000);
        X(1,  7,1'b1,32'h018,32'h00000040);
        X(1,  8,1'b0,32'h018,32'h00000000);
        X(1,  9,1'b0,32'h01C,32'h00000000);
        // ---------- [2] branch_flush  (lenh sai duong khong duoc co tac dung) ----------
        pname[2] = "branch_flush"; halt_pc_t[2] = 32'h54; ntx_t[2] = 0;
        P(2,  0,32'h00100093);   // 0x000: addi x1,x0,1
        P(2,  1,32'h00108663);   // 0x004: beq  x1,x1,+12
        P(2,  2,32'h00102023);   // 0x008: sw   x1,0(x0)
        P(2,  3,32'h00000463);   // 0x00C: beq  x0,x0,+8
        P(2,  4,32'h00700113);   // 0x010: addi x2,x0,7
        P(2,  5,32'h00109463);   // 0x014: bne  x1,x1,+8
        P(2,  6,32'h00900193);   // 0x018: addi x3,x0,9
        P(2,  7,32'h00009663);   // 0x01C: bne  x1,x0,+12
        P(2,  8,32'h00402203);   // 0x020: lw   x4,4(x0)
        P(2,  9,32'h06300293);   // 0x024: addi x5,x0,99
        P(2, 10,32'h00B00313);   // 0x028: addi x6,x0,11
        P(2, 11,32'h00400393);   // 0x02C: addi x7,x0,4
        P(2, 12,32'h00740433);   // 0x030: add  x8,x8,x7
        P(2, 13,32'hFFF38393);   // 0x034: addi x7,x7,-1
        P(2, 14,32'hFE039CE3);   // 0x038: bne  x7,x0,-8
        P(2, 15,32'h00500493);   // 0x03C: addi x9,x0,5
        P(2, 16,32'h00948463);   // 0x040: beq  x9,x9,+8
        P(2, 17,32'h00100513);   // 0x044: addi x10,x0,1
        P(2, 18,32'h00948463);   // 0x048: beq  x9,x9,+8
        P(2, 19,32'h00100593);   // 0x04C: addi x11,x0,1
        P(2, 20,32'h00600613);   // 0x050: addi x12,x0,6
        P(2, 21,32'h00000063);   // 0x054: beq  x0,x0,0   (halt)
        E(2, 1,32'h00000001);
        E(2, 2,32'h00000007);
        E(2, 3,32'h00000009);
        E(2, 6,32'h0000000B);
        E(2, 8,32'h0000000A);
        E(2, 9,32'h00000005);
        E(2,12,32'h00000006);
        // ---------- [3] jumps  (JAL, JALR, goi ham/tra ve, LUI) ----------
        pname[3] = "jumps"; halt_pc_t[3] = 32'h48; ntx_t[3] = 0;
        P(3,  0,32'h00100113);   // 0x000: addi x2,x0,1
        P(3,  1,32'h00C000EF);   // 0x004: jal  x1,+12
        P(3,  2,32'h00200193);   // 0x008: addi x3,x0,2
        P(3,  3,32'h00000863);   // 0x00C: beq  x0,x0,+16
        P(3,  4,32'h00900513);   // 0x010: addi x10,x0,9
        P(3,  5,32'h00150513);   // 0x014: addi x10,x10,1
        P(3,  6,32'h00008067);   // 0x018: jalr x0,0(x1)
        P(3,  7,32'h00400213);   // 0x01C: addi x4,x0,4
        P(3,  8,32'h02C00293);   // 0x020: addi x5,x0,44
        P(3,  9,32'h00028367);   // 0x024: jalr x6,0(x5)
        P(3, 10,32'h04D00393);   // 0x028: addi x7,x0,77
        P(3, 11,32'h12345437);   // 0x02C: lui  x8,0x12345
        P(3, 12,32'h67840413);   // 0x030: addi x8,x8,1656
        P(3, 13,32'hFFFFF4B7);   // 0x034: lui  x9,0xFFFFF
        P(3, 14,32'h00001037);   // 0x038: lui  x0,0x1
        P(3, 15,32'h008005EF);   // 0x03C: jal  x11,+8
        P(3, 16,32'h07B00613);   // 0x040: addi x12,x0,123
        P(3, 17,32'h00D00693);   // 0x044: addi x13,x0,13
        P(3, 18,32'h00000063);   // 0x048: beq  x0,x0,0   (halt)
        E(3, 1,32'h00000008);
        E(3, 2,32'h00000001);
        E(3, 3,32'h00000002);
        E(3, 4,32'h00000004);
        E(3, 5,32'h0000002C);
        E(3, 6,32'h00000028);
        E(3, 8,32'h12345678);
        E(3, 9,32'hFFFFF000);
        E(3,10,32'h0000000A);
        E(3,11,32'h00000040);
        E(3,13,32'h0000000D);
        // ---------- [4] signed_compare  (slt/sltu/slti/sltiu va nhanh co dau / khong dau) ----------
        pname[4] = "signed_compare"; halt_pc_t[4] = 32'h68; ntx_t[4] = 0;
        P(4,  0,32'hFFB00093);   // 0x000: addi x1,x0,-5
        P(4,  1,32'h00300113);   // 0x004: addi x2,x0,3
        P(4,  2,32'h0020A1B3);   // 0x008: slt  x3,x1,x2
        P(4,  3,32'h0020B233);   // 0x00C: sltu x4,x1,x2
        P(4,  4,32'hFFC0A293);   // 0x010: slti x5,x1,-4
        P(4,  5,32'hFFC0B313);   // 0x014: sltiu x6,x1,-4
        P(4,  6,32'hFFF12393);   // 0x018: slti x7,x2,-1
        P(4,  7,32'hFFF13413);   // 0x01C: sltiu x8,x2,-1
        P(4,  8,32'h0020C463);   // 0x020: blt  x1,x2,+8
        P(4,  9,32'h00100493);   // 0x024: addi x9,x0,1
        P(4, 10,32'h0020D463);   // 0x028: bge  x1,x2,+8
        P(4, 11,32'h00200513);   // 0x02C: addi x10,x0,2
        P(4, 12,32'h0020E463);   // 0x030: bltu x1,x2,+8
        P(4, 13,32'h00300593);   // 0x034: addi x11,x0,3
        P(4, 14,32'h0020F463);   // 0x038: bgeu x1,x2,+8
        P(4, 15,32'h00400613);   // 0x03C: addi x12,x0,4
        P(4, 16,32'h00215463);   // 0x040: bge  x2,x2,+8
        P(4, 17,32'h00500693);   // 0x044: addi x13,x0,5
        P(4, 18,32'h00214463);   // 0x048: blt  x2,x2,+8
        P(4, 19,32'h00600713);   // 0x04C: addi x14,x0,6
        P(4, 20,32'h800007B7);   // 0x050: lui  x15,0x80000
        P(4, 21,32'h0007C463);   // 0x054: blt  x15,x0,+8
        P(4, 22,32'h00700813);   // 0x058: addi x16,x0,7
        P(4, 23,32'h00F06463);   // 0x05C: bltu x0,x15,+8
        P(4, 24,32'h00800893);   // 0x060: addi x17,x0,8
        P(4, 25,32'h00900913);   // 0x064: addi x18,x0,9
        P(4, 26,32'h00000063);   // 0x068: beq  x0,x0,0   (halt)
        E(4, 1,32'hFFFFFFFB);
        E(4, 2,32'h00000003);
        E(4, 3,32'h00000001);
        E(4, 5,32'h00000001);
        E(4, 6,32'h00000001);
        E(4, 8,32'h00000001);
        E(4,10,32'h00000002);
        E(4,11,32'h00000003);
        E(4,14,32'h00000006);
        E(4,15,32'h80000000);
        E(4,18,32'h00000009);
        // ---------- [5] x0  (x0 luon bang 0) ----------
        pname[5] = "x0"; halt_pc_t[5] = 32'h38; ntx_t[5] = 2;
        P(5,  0,32'h00500013);   // 0x000: addi x0,x0,5
        P(5,  1,32'h000000B3);   // 0x004: add  x1,x0,x0
        P(5,  2,32'h00402003);   // 0x008: lw   x0,4(x0)
        P(5,  3,32'h00100113);   // 0x00C: addi x2,x0,1
        P(5,  4,32'h40210033);   // 0x010: sub  x0,x2,x2
        P(5,  5,32'h002001B3);   // 0x014: add  x3,x0,x2
        P(5,  6,32'h00600213);   // 0x018: addi x4,x0,6
        P(5,  7,32'h00420033);   // 0x01C: add  x0,x4,x4
        P(5,  8,32'h004002B3);   // 0x020: add  x5,x0,x4
        P(5,  9,32'h00802003);   // 0x024: lw   x0,8(x0)
        P(5, 10,32'h00200333);   // 0x028: add  x6,x0,x2
        P(5, 11,32'h00000463);   // 0x02C: beq  x0,x0,+8
        P(5, 12,32'h00700393);   // 0x030: addi x7,x0,7
        P(5, 13,32'h00800413);   // 0x034: addi x8,x0,8
        P(5, 14,32'h00000063);   // 0x038: beq  x0,x0,0   (halt)
        E(5, 2,32'h00000001);
        E(5, 3,32'h00000001);
        E(5, 4,32'h00000006);
        E(5, 5,32'h00000006);
        E(5, 6,32'h00000001);
        E(5, 8,32'h00000008);
        X(5,  0,1'b0,32'h004,32'h00000000);
        X(5,  1,1'b0,32'h008,32'h00000000);
        // ---------- [6] mem_order  (thu tu ghi/doc bo nho) ----------
        pname[6] = "mem_order"; halt_pc_t[6] = 32'h50; ntx_t[6] = 14;
        P(6,  0,32'h01100093);   // 0x000: addi x1,x0,17
        P(6,  1,32'h02200113);   // 0x004: addi x2,x0,34
        P(6,  2,32'h03300193);   // 0x008: addi x3,x0,51
        P(6,  3,32'h02102023);   // 0x00C: sw   x1,32(x0)
        P(6,  4,32'h02202023);   // 0x010: sw   x2,32(x0)
        P(6,  5,32'h02302223);   // 0x014: sw   x3,36(x0)
        P(6,  6,32'h02002203);   // 0x018: lw   x4,32(x0)
        P(6,  7,32'h02402283);   // 0x01C: lw   x5,36(x0)
        P(6,  8,32'h02802303);   // 0x020: lw   x6,40(x0)
        P(6,  9,32'h02402423);   // 0x024: sw   x4,40(x0)
        P(6, 10,32'h02802383);   // 0x028: lw   x7,40(x0)
        P(6, 11,32'h00520433);   // 0x02C: add  x8,x4,x5
        P(6, 12,32'h02802623);   // 0x030: sw   x8,44(x0)
        P(6, 13,32'h02C02483);   // 0x034: lw   x9,44(x0)
        P(6, 14,32'h03000513);   // 0x038: addi x10,x0,48
        P(6, 15,32'h00952023);   // 0x03C: sw   x9,0(x10)
        P(6, 16,32'h00852223);   // 0x040: sw   x8,4(x10)
        P(6, 17,32'h00052583);   // 0x044: lw   x11,0(x10)
        P(6, 18,32'h00452603);   // 0x048: lw   x12,4(x10)
        P(6, 19,32'h00C586B3);   // 0x04C: add  x13,x11,x12
        P(6, 20,32'h00000063);   // 0x050: beq  x0,x0,0   (halt)
        E(6, 1,32'h00000011);
        E(6, 2,32'h00000022);
        E(6, 3,32'h00000033);
        E(6, 4,32'h00000022);
        E(6, 5,32'h00000033);
        E(6, 6,32'hD4FE0FBE);
        E(6, 7,32'h00000022);
        E(6, 8,32'h00000055);
        E(6, 9,32'h00000055);
        E(6,10,32'h00000030);
        E(6,11,32'h00000055);
        E(6,12,32'h00000055);
        E(6,13,32'h000000AA);
        W(6, 8,32'h00000022);
        W(6, 9,32'h00000033);
        W(6,10,32'h00000022);
        W(6,11,32'h00000055);
        W(6,12,32'h00000055);
        W(6,13,32'h00000055);
        X(6,  0,1'b1,32'h020,32'h00000011);
        X(6,  1,1'b1,32'h020,32'h00000022);
        X(6,  2,1'b1,32'h024,32'h00000033);
        X(6,  3,1'b0,32'h020,32'h00000000);
        X(6,  4,1'b0,32'h024,32'h00000000);
        X(6,  5,1'b0,32'h028,32'h00000000);
        X(6,  6,1'b1,32'h028,32'h00000022);
        X(6,  7,1'b0,32'h028,32'h00000000);
        X(6,  8,1'b1,32'h02C,32'h00000055);
        X(6,  9,1'b0,32'h02C,32'h00000000);
        X(6, 10,1'b1,32'h030,32'h00000055);
        X(6, 11,1'b1,32'h034,32'h00000055);
        X(6, 12,1'b0,32'h030,32'h00000000);
        X(6, 13,1'b0,32'h034,32'h00000000);
        // ---------- [7] shifts  (slli/srli/srai/sll/srl/sra, dich 0 va 31) ----------
        pname[7] = "shifts"; halt_pc_t[7] = 32'h48; ntx_t[7] = 0;
        P(7,  0,32'hFFF00093);   // 0x000: addi x1,x0,-1
        P(7,  1,32'h01F09113);   // 0x004: slli x2,x1,31
        P(7,  2,32'h01F15193);   // 0x008: srli x3,x2,31
        P(7,  3,32'h41F15213);   // 0x00C: srai x4,x2,31
        P(7,  4,32'h40415293);   // 0x010: srai x5,x2,4
        P(7,  5,32'h00415313);   // 0x014: srli x6,x2,4
        P(7,  6,32'h00009393);   // 0x018: slli x7,x1,0
        P(7,  7,32'h01F00413);   // 0x01C: addi x8,x0,31
        P(7,  8,32'h008094B3);   // 0x020: sll  x9,x1,x8
        P(7,  9,32'h0084D533);   // 0x024: srl  x10,x9,x8
        P(7, 10,32'h4084D5B3);   // 0x028: sra  x11,x9,x8
        P(7, 11,32'h02100613);   // 0x02C: addi x12,x0,33
        P(7, 12,32'h00C096B3);   // 0x030: sll  x13,x1,x12
        P(7, 13,32'h00C0D733);   // 0x034: srl  x14,x1,x12
        P(7, 14,32'h40C157B3);   // 0x038: sra  x15,x2,x12
        P(7, 15,32'h0550C813);   // 0x03C: xori x16,x1,85
        P(7, 16,32'h07F16893);   // 0x040: ori  x17,x2,127
        P(7, 17,32'hFF00F913);   // 0x044: andi x18,x1,-16
        P(7, 18,32'h00000063);   // 0x048: beq  x0,x0,0   (halt)
        E(7, 1,32'hFFFFFFFF);
        E(7, 2,32'h80000000);
        E(7, 3,32'h00000001);
        E(7, 4,32'hFFFFFFFF);
        E(7, 5,32'hF8000000);
        E(7, 6,32'h08000000);
        E(7, 7,32'hFFFFFFFF);
        E(7, 8,32'h0000001F);
        E(7, 9,32'h80000000);
        E(7,10,32'h00000001);
        E(7,11,32'hFFFFFFFF);
        E(7,12,32'h00000021);
        E(7,13,32'hFFFFFFFE);
        E(7,14,32'h7FFFFFFF);
        E(7,15,32'hC0000000);
        E(7,16,32'hFFFFFFAA);
        E(7,17,32'h8000007F);
        E(7,18,32'hFFFFFFF0);

        for (ti = 0; ti < NT; ti = ti + 1)
            for (mi = 0; mi < 3; mi = mi + 1)
                run_case(ti, mi);

        $display("==============================");
        if (errors == 0) $display("CORE FULL TEST PASSED  (%0d chuong trinh x 3 mode)", NT);
        else             $display("CORE FULL TEST FAILED  (%0d loi)", errors);
        $display("==============================");
        $finish;
    end

endmodule
