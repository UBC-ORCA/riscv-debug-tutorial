#DBG-STEP-13: an interrupt raised while stepping is not taken until dcsr.step is cleared
#The ROM raises it with a delay of PARAM / 2 cycles just before dret, so a sweep moves it across the step
#It must then be taken right after the last dret with mepc = dpc, which is also DBG-DRET-08
#include "step_common.inc"
    .equ MEIE, 0x800
    .section .text
    .globl _start
_start:
    la   x5, handler
    csrw mtvec, x5
    li   x5, MEIE
    csrw mie, x5
    csrsi mstatus, 8
    START

body:
    addi x10, x0, 7
    N
    addi x11, x0, 3
    N    raise_irq
    addi x12, x10, 1
    N
    mul  x13, x10, x11
    N
    div  x14, x13, x11
    N    check_pending
    jal  x0, 1f
    j    fail
1:  N
    csrw mscratch, x14
    N    check_pending
    addi x15, x14, 1
    N    check_pending
body_end:
    beqz x28, stepped_pass
    la   x5, rom_row
    lw   x5, 0(x5)
    la   x6, rom_table_end
    bne  x5, x6, fail
    li   x5, 1
    bne  x31, x5, fail
    li   x5, 0x8000000b
    bne  x24, x5, fail
    la   x5, body_end
    bne  x25, x5, fail
    PASS_FAIL
    .balign 4
handler:
    addi x31, x31, 1
    csrr x24, mcause
    csrr x25, mepc
    li   x26, IRQ_CLEAR
    sw   x0, 0(x26)
#The clear must reach mip before mret
1:  csrr x26, mip
    slli x26, x26, 20
    bltz x26, 1b
    mret
    DEBUG_ROM
rom_init:
    jr   x9
raise_irq:
    li   x7, PARAM
    lw   x8, 0(x7)
    srli x8, x8, 1
    li   x7, IRQ_REQ
    sw   x8, 0(x7)
    jr   x9
#mip.meip must be set, so the interrupt really is pending while stepping
check_pending:
    csrr x8, mip
    li   x7, MEIE
    and  x8, x8, x7
    beqz x8, rom_fail
    jr   x9
