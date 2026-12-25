#DBG-HALT-07: halt request around a faulting instruction
#PARAM bits 9:8 pick the fault: 0 illegal, 1 misaligned load, 2 ecall, 3 misaligned store
#The low 8 bits are the debug_req delay
#A halt is legal before the fault with no trap CSR written, or in the handler with all of them written
#include "halt_common.inc"
    .globl _start
_start:
    la   x9, handler
    csrw mtvec, x9
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    la   x12, cold
    li   x20, 0
    li   x9, 1
    csrw mcause, x9
    csrw mepc, x0
    srli x19, x6, 8
    andi x6, x6, 0xFF
    li   x10, 1
    li   x11, 2
    beqz x19, k0
    beq  x19, x10, k1
    beq  x19, x11, k2
    j    k3
.macro KIND cause, inst:vararg
    li   x17, \cause
    la   x18, .Lf\@
    sw   x6, REQ(x5)
    PAD  4, 0
    AT 0
    lw   x15, 0(x12)
.Lf\@:
    AT 0
    \inst
    AT 1
    addi x20, x20, 16
    AT 17
    j    joined
.endm
    .balign 64
k0:
    KIND 2, .word 0xFFFFFFFF
    .balign 64
k1:
    KIND 4, lw x16, 1(x12)
    .balign 64
k2:
    KIND 11, ecall
    .balign 64
k3:
    KIND 6, sw x16, 1(x12)
joined:
    WAIT_COUNT 1, 17
    li   x9, 17
    bne  x20, x9, fail
    bne  x21, x17, fail
    bne  x22, x18, fail
    CHECK_ENTRY 1, 3
    lw   x10, R_DPC(x7)
    lw   x11, R_MCAUSE(x7)
    lw   x13, R_MEPC(x7)
#The handler and the resumed code are both past the fault
    la   x9, handler
    bgeu x10, x9, after_trap
    bgtu x10, x18, after_trap
    li   x9, 1
    bne  x11, x9, fail
    bnez x13, fail
    j    pass
after_trap:
    bne  x11, x17, fail
#The handler moves mepc on by 4 near its end
    beq  x13, x18, pass
    addi x18, x18, 4
    beq  x13, x18, pass
    j    fail
    .balign 64
handler:
    AT 0
    addi x20, x20, 1
    AT 1
    csrr x21, mcause
    AT 1
    csrr x22, mepc
    AT 1
    addi x23, x22, 4
    AT 1
    csrw mepc, x23
    AT 1
    mret
#include "halt_rom.inc"
