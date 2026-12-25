#DBG-HALT-11: debug_req arriving while an ebreak is already entering debug mode
#PARAM is the debug_req delay, the ROM sets dcsr.ebreakm and steps dpc over the ebreak
#The harness drops the request once halted, so 2 or 3 entries are legal
#define ROM_EBREAKM 1
#include "halt_common.inc"
    .globl _start
_start:
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    li   x20, 0
    sw   x0, REQ(x5)
    WAIT_COUNT 1, 0
    sw   x6, REQ(x5)
    .rept 8
    addi x20, x20, 1
    .endr
    ebreak
    .rept 8
    addi x20, x20, 1
    .endr
    li   x8, 300
spin:
    addi x8, x8, -1
    bnez x8, spin
    li   x9, 16
    bne  x20, x9, fail
    lw   x9, R_COUNT(x7)
    addi x9, x9, -2
    li   x10, 1
    bgtu x9, x10, fail
    j    pass
#include "halt_rom.inc"
