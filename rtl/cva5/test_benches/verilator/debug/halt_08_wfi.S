#DBG-HALT-08: halt while wfi instructions run, each must act as a nop
#PARAM is the debug_req delay
#include "halt_common.inc"
    .globl _start
_start:
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    li   x20, 0
    sw   x6, REQ(x5)
    .set n, 0
    .rept 40
    AT n
    wfi
    AT n
    addi x20, x20, 1
    .set n, n+1
    .endr
    WAIT_COUNT 1, 40
    li   x9, 40
    bne  x20, x9, fail
    CHECK_ENTRY 1, 3
    j    pass
#include "halt_rom.inc"
