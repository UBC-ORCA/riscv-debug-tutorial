#DBG-HALT-04: halt from M, S and U
#PARAM bits 9:8 are the privilege, 3 is M, 1 is S, 0 is U, low bits are the delay
#include "halt_common.inc"
    .globl _start
_start:
    la   x5, trap
    csrw mtvec, x5
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    srli x19, x6, 8
    andi x6, x6, 0xFF
    li   x20, 0
    li   x9, 0x1800
    csrc mstatus, x9
    slli x9, x19, 11
    csrs mstatus, x9
    la   x9, target
    csrw mepc, x9
    mret
target:
    sw   x6, REQ(x5)
    WAIT_COUNT 1, 0
#ecall reports the privilege the program really resumed in
resumed_ecall:
    ecall
    j    fail
trap:
    csrr x10, mepc
    la   x11, resumed_ecall
    bne  x10, x11, fail
    csrr x10, mcause
    addi x11, x19, 8
    bne  x10, x11, fail
    lw   x26, R_DCSR(x7)
    li   x24, 1
    mv   x25, x19
    jal  x31, check_entry
    j    pass
#include "halt_rom.inc"
