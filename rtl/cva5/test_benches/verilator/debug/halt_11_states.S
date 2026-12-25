#DBG-HALT-11: held debug_req arriving in every gc_unit state
#PARAM is the debug_req delay, sweep it over the whole block
#include "halt_common.inc"
    .globl _start
_start:
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    la   x12, cold
    li   x20, 0
    li   x9, 0x1800
    csrs mstatus, x9
    la   x9, mret_target
    csrw mepc, x9
    li   x13, 5
    sw   x6, REQ(x5)
    PAD  8, 0
    .set n, 0
    .rept 3
    AT n
    sw   x13, 128+64*n(x12)
    AT n
    fence.i
    AT n
    addi x20, x20, 1
    .set n, n+1
    AT n
    sfence.vma
    AT n
    addi x20, x20, 1
    .set n, n+1
    AT n
    csrw mscratch, x20
    AT n
    addi x20, x20, 1
    .set n, n+1
    AT n
    lw   x14, 0(x12)
    AT n
    csrw satp, x0
    AT n
    addi x20, x20, 1
    .set n, n+1
    .endr
    AT 12
    mret
    j    fail
mret_target:
    AT 12
    addi x20, x20, 1
    WAIT_COUNT 1, 13
    li   x9, 13
    bne  x20, x9, fail
    csrr x9, mscratch
    li   x10, 10
    bne  x9, x10, fail
    CHECK_ENTRY 1, 3
    j    pass
#include "halt_rom.inc"
