#DBG-HALT-05: halt request and interrupt together
#PARAM below 256: both raised on the same edge, the halt must win
#PARAM from 256: interrupt after 100 cycles, halt after the low 8 bits, to sweep the offset between them
#x20 becomes 1 in the first handler instruction
#include "halt_common.inc"
    .globl _start
_start:
    la   x9, irq_handler
    csrw mtvec, x9
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    li   x20, 0
    la   x18, after_irq
    li   x9, 1
    csrw mcause, x9
    csrw mepc, x0
    li   x9, 0x800
    csrw mie, x9
    csrsi mstatus, 8
    srli x19, x6, 8
    andi x6, x6, 0xFF
    li   x8, 2000
    li   x10, 100
    bnez x19, offset
    sw   x6, BOTH(x5)
main_entry:
    AT 0
    j    main_loop
offset:
    sw   x10, IRQ(x5)
    sw   x6, REQ(x5)
#Interrupted here, the handler returns to after_irq
main_loop:
    AT 0
    lw   x9, R_COUNT(x7)
    AT 0
    addi x8, x8, -1
    AT 0
    bnez x8, main_loop
    j    fail

    .balign 4
irq_handler:
    AT 0
    addi x20, x20, 1
    AT 1
    csrr x21, mcause
    AT 1
    csrr x22, mepc
    AT 1
    sw   x0, IRQCLR(x5)
irq_wait:
    AT 1
    csrr x23, mip
    AT 1
    srli x23, x23, 11
    AT 1
    andi x23, x23, 1
    AT 1
    bnez x23, irq_wait
    AT 1
    nop
    AT 1
    csrw mepc, x18
    AT 1
    mret
after_irq:
    WAIT_COUNT 1, 1
    li   x9, 1
    bne  x20, x9, fail
    li   x9, 0x8000000B
    bne  x21, x9, fail
    la   x9, main_entry
    bltu x22, x9, fail
    la   x9, irq_handler
    bgeu x22, x9, fail
    CHECK_ENTRY 1, 3
#Trap CSRs at the halt must agree with where it halted
    lw   x10, R_DPC(x7)
    lw   x11, R_MCAUSE(x7)
    la   x9, irq_handler
    bgeu x10, x9, halted_after_irq
    li   x9, 1
    bne  x11, x9, fail
    lw   x11, R_MEPC(x7)
    bnez x11, fail
    j    pass
halted_after_irq:
#Never allowed when both rise together
    beqz x19, fail
    bne  x11, x21, fail
    j    pass
#include "halt_rom.inc"
