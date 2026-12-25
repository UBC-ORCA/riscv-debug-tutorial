#DBG-STEP-07: a stepped ebreak with ebreakm = 1 halts on itself with cause 1 and writes no trap CSR
#The ROM then clears ebreakm, and the same ebreak must trap and halt at the handler, part of DBG-STEP-11
#include "step_common.inc"
    .section .text
    .globl _start
_start:
    la   x5, handler
    csrw mtvec, x5
    la   x29, after
    START

body:
    csrw mcause, x0
    N
    csrw mepc, x0
    N
    csrw mtval, x0
    N
    addi x10, x0, 1
    N
target:
    ebreak
    ROW  target, CAUSE_EBREAK, 0, 0, 0, clear_ebreakm
    TRAP 3, target, target
after:
    N
    addi x10, x10, 1
    FINISH 1
    li   x5, 2
    bne  x10, x5, fail
    PASS_FAIL
    HANDLER
    DEBUG_ROM
rom_init:
    li   x8, DCSR_EBREAKM
    csrs CSR_DCSR, x8
    jr   x9
clear_ebreakm:
    li   x8, DCSR_EBREAKM
    csrc CSR_DCSR, x8
    jr   x9
