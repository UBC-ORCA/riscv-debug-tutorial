#DBG-HALT-10: debug_req held through reset, run with +halt_at_reset
#dpc must be the reset vector and nothing may have run
#include "halt_common.inc"
    .globl _start
_start:
    addi x20, x0, 1
    la   x7, rom_data
    lw   x9, R_COUNT(x7)
    li   x10, 1
    bne  x9, x10, fail
    lw   x9, R_DPC(x7)
    la   x10, _start
    bne  x9, x10, fail
    lw   x9, R_X20(x7)
    li   x10, 1
    beq  x9, x10, fail
    lw   x9, R_DCSR(x7)
    andi x9, x9, 0x1C3
    li   x10, 0xC3
    bne  x9, x10, fail
    j    pass
#include "halt_rom.inc"
