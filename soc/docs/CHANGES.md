# Thay doi so voi core goc

## Them de co stall + APB
| File | Thay doi |
|---|---|
| P_C.sv | them input `stall`; PC chi cap nhat khi !stall |
| master.sv -> cpu_core.sv | them `stall`, giao dien bo nho du lieu (dmem_*), WE3 = RegWrite & ~stall; bo `trigger` (khong dung) |
| orange.sv | bo data_mem ra ngoai; them cong ReadData (vao) va WriteData (ra) |
| green.sv | them tham so INSTR_FILE |
| soc_top.sv (moi) | giai ma RAM/APB, mux du lieu doc, chan ghi RAM khi stall, noi cau APB + 3 ngoai vi |
| apb_master/decoder, apb_gpio/uart/timer (moi) | cau APB va ngoai vi |

## Loi tim thay trong core goc (da sua)
1. data_mem.sv: `logic [..] addr = A[16:0]` (va addressing_mode, zero_extend) chi gan MOT LAN luc t=0, khong theo A -> doi sang `wire`.
2. data_mem.sv: doc 128KB trong always_comb lam Icarus Verilog treo khi bien dich -> viet lai bang wire byte b0..b3.
3. alu.sv: SLT (0101) va SGE (1001) so sanh KHONG dau (SrcA, SrcB la logic khong dau) -> them $signed. Test: slt(-1, 11) phai = 1.
4. alu.sv: u_SrcA/u_SrcB chi gan trong 2 nhanh -> latch (Verilator bao) -> bo, so sanh truc tiep.
5. reg_file.sv: x0 chua tung duoc ghi nen doc ra 'x' tren mo phong 4 trang thai -> khoi tao 0 va ep doc x0 = 0.
6. control.sv: nhieu tin hieu khong duoc gan o moi nhanh (ResultSrc cho store/branch...) -> latch -> them gia tri mac dinh dau khoi.
7. inst_mem.sv: mang khai bao [bfc00fff:bfc00000] nhung index 12 bit 0..fff (chi chay duoc nho cach Verilator xu ly) -> mang [0:4095].
8. inst_mem/data_mem: duong dan tuyet doi tren may Mac trong *_path.txt -> doi sang tham so INIT_FILE va +PROG=.

## Gioi han con lai cua ISA goc (khong sua, chi bao)
Chi co beq/bne (khong blt/bge/bltu/bgeu), khong slti/sltiu, khong auipc.
