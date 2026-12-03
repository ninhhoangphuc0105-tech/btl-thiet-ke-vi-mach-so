# Dự án Vivado SoC RISC-V APB

## Mở dự án và chạy mô phỏng

1. Giải nén toàn bộ ZIP vào một thư mục, ví dụ `C:\RISC_V_APB_SOC_v3`. Giữ các thư mục con cạnh file dự án.
2. Trong Vivado 2026.1, chọn **File → Open Project** và mở `RISC_V_APB_SOC.xpr`. **Design Sources** dùng `soc_top` làm top RTL. **Simulation Sources** chứa 16 testbench, với `tb_soc` là top mô phỏng mặc định.
3. Chọn **Flow Navigator → Simulation → Run Simulation → Run Behavioral Simulation**. Kiểm tra **Tcl Console** có dòng `SOC TEST PASSED` và thời gian kết thúc `4015 ns`.
4. Trong cửa sổ **Wave**, bấm **Zoom Fit** để thấy toàn bộ khoảng 0–4,015 µs. Mở `waves/tb_soc.wcfg` qua **File → Simulation Waveform → Open Configuration** nếu cửa sổ chưa hiện các nhóm tín hiệu APB, CPU, UART, GPIO và Timer. [Hướng dẫn cửa sổ sóng của AMD](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation/Using-the-Zoom-Feature-Buttons)

Để xem kết quả lưu sẵn, mở project rồi chọn **Flow → Open Static Simulation** và mở `waves/tb_soc.wdb`. Nếu cần, mở tiếp `waves/tb_soc.wcfg`. File WDB chứa dữ liệu theo thời gian. File WCFG chứa danh sách tín hiệu và các mốc đánh dấu. `waves/tb_soc.log` chứa log chạy SoC. [Hướng dẫn mở mô phỏng đã lưu của AMD](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation/Opening-a-Previously-Saved-Simulation-Run)

## Đọc dạng sóng của tb_soc

Click vào sóng để đặt con trỏ tại một thời điểm và đọc cột **Value**. Dùng **Zoom In** để thấy từng chu kỳ clock 10 ns. Các bus địa chỉ, dữ liệu và PC được đặt sẵn ở hệ thập lục phân.

| Khoảng thời gian | Tín hiệu cần xem | Kết quả trong lần chạy mẫu |
| --- | --- | --- |
| 120–180 ns | `clk`, `PSEL`, `PENABLE`, `PREADY`, `PADDR`, `PWRITE`, `PWDATA`, `PRDATA` | Ghi `0xA5` vào GPIO `0x100` tại sườn lên 145 ns. Đọc từ cùng địa chỉ, nhận `0x3C` tại 175 ns. |
| 310–360 ns | `PSEL_UART`, `PENABLE`, `PREADY`, `mem_valid`, `mem_ready`, `debug_stall`, `debug_pc` | Ghi UART `0x200`. ACCESS chờ đúng hai chu kỳ với `PREADY=0`. Trong hai chu kỳ này PC giữ `0x3C`. Giao dịch hoàn tất ở sườn lên 355 ns. |
| 365–1315 ns | `uart_tx`, `tx_bit`, `tx_busy`, `rx_byte` | Khung đầu bắt đầu ở 365 ns. Testbench xác nhận `H = 0x48` tại 1315 ns, `I = 0x49` tại 2435 ns và `! = 0x21` tại 3555 ns. |
| 0–4015 ns | `gpio_out`, `timer_irq` | GPIO đổi `A5 → 3C → FF` tại 145, 215 và 3815 ns. IRQ lên ở 505 ns và hạ ở 3735 ns khi phần mềm tắt IRQ. Cờ timeout được xóa ở 3775 ns. |

- **APB.** Tại 126 ns, xem pha SETUP với `PSEL=1`, `PENABLE=0`. Tại 136 ns, xem pha ACCESS với `PSEL=1`, `PENABLE=1`, `PREADY=1`. Transfer chốt ở sườn lên kế tiếp khi cả ba tín hiệu cùng bằng 1. `PWRITE=1` dùng `PWDATA`, còn `PWRITE=0` đọc `PRDATA`.
- **Stall.** Tại 326 và 336 ns, `PENABLE=1`, `PREADY=0`, `mem_valid=1`, `mem_ready=0` và `debug_stall=1`. So `debug_pc` qua các sườn lên để thấy PC giữ nguyên. `debug_stall` còn phản ánh stall do hazard của pipeline. Ví dụ PC trong giao dịch GPIO chuyển từ `0x1C` sang `0x20` qua sườn lên 175 ns.
- **UART.** Đường TX nhàn rỗi ở 1. Sau cạnh xuống của start bit là 8 bit dữ liệu, bit thấp trước, rồi stop bit ở 1. Mỗi bit trong testbench dài 100 ns. Với ký tự `H`, đọc `uart_tx` ở giữa các bit dữ liệu tại 515, 615, …, 1215 ns để lấy lần lượt `0 0 0 1 0 0 1 0`. Đối chiếu log `UART nhan: 'H' (0x48)`.

Các số trong ngoặc vuông của log có đơn vị ps. Ví dụ `[145000]` tương ứng 145 ns trên sóng.

## Chạy testbench khác và nạp chương trình

Để chạy một testbench khác, đóng mô phỏng đang mở. Trong **Sources → Simulation Sources**, nhấp phải module testbench và chọn **Set as Top**, rồi chạy **Run Behavioral Simulation**. Chọn lại `tb_soc` để trở về mô phỏng SoC.

Để chạy cả 16 testbench, nhập lệnh sau trong **Tcl Console** của project đang mở. Script trả lại top mô phỏng ban đầu khi chạy xong.

```tcl
source [file join [get_property DIRECTORY [current_project]] scripts run_all_tests.tcl]
```

`tb_soc` nạp `program/program.mem` vào ROM bằng `$readmemh`. Vivado tự đưa file này từ Simulation Sources vào thư mục chạy XSim. Nếu sửa Assembly, tạo lại file MEM từ thư mục gốc của gói rồi chạy lại mô phỏng.

```powershell
python scripts/asm.py program/program.S program/program.mem
```

Nếu cần tạo lại file dự án, mở Vivado, đóng project đang mở rồi chạy `source {C:/RISC_V_APB_SOC_v3/scripts/create_project.tcl}` với đường dẫn thực tế.

## Cau truc
rtl/ (core pipeline, apb, peripheral, memory, soc_top.sv) - tb/ - program/ (program.S, program.mem) - scripts/
Memory map: GPIO 0x100, UART 0x200, TIMER 0x300. PC reset = 0x00000000 (ROM o dia chi 0).

## Cac loi RTL da sua so voi ban pipeline goc (moi cho deu co the tim bang "[FIX]")
- execute.sv: module Nway_assos (cache) khong ton tai -> loi elaborate. Cache khong dung -> noi hang.
- PC.sv: PC reset = 0xbfc00000 nhung ROM chi tra lenh o dia chi 0 -> CPU chay NOP mai mai. Dat reset = 0.
- register_file.sv: thanh ghi khong khoi tao -> x0 doc ra X. Khoi tao = 0 va x0 luon doc ra 0.
- control_unit.sv: nhieu tin hieu khong duoc gan o moi nhanh (latch) -> branch/store giu ResultSrc cua lenh truoc
  (vd bne ngay sau lw bi coi la LOAD -> sinh giao dich APB doc thua). Them gia tri mac dinh. Them SLTI/SLTIU.
- alu.sv: so sanh co dau (SLT/BLT/BGE) dang dung so sanh khong dau; Zero/ket qua bi latch. Da sua.
- execute.sv, writeback.sv: gan mang mux tung phan tu (an toan hon cho xsim).

## Testbench
tb_soc (SoC + chuong trinh HI!), tb_core_full (chuong trinh dinh huong: forwarding, load-use, branch flush, JAL/JALR,
LUI, so sanh co dau, x0...), tb_core_random (24 chuong trinh ngau nhien so voi mo hinh Python rv.py, moi cai 3 che do
bo nho cham), tb_alu, tb_alu_edge, tb_control_unit, tb_extend, tb_hazard_unit, tb_pc, tb_regfile, tb_apb_decoder,
tb_apb_master, tb_gpio, tb_gpio_pattern, tb_timer, tb_uart.
Gioi han: UART chi co TX; core khong ho tro ECALL/CSR/MUL/DIV.
