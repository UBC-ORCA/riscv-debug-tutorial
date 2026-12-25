#DBG-HALT-06: debug_req drops before the halt is taken
#PARAM bits 15:8 are the pulse length, low bits are the delay
#The pulse may be lost, but the program must finish and a later held request must still halt the core
#halt_09_pulse.S sets STRICT, where the pulse itself must halt the core
#include "halt_common.inc"
    .globl _start
_start:
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    la   x12, cold
    li   x13, 1000
    li   x14, 7
    li   x20, 0
    la   x19, pulse_mret
    csrw mepc, x19
    li   x9, 0x1800
    csrs mstatus, x9
    srli x9, x6, 8
    slli x9, x9, 16
    andi x6, x6, 0xFF
    or   x6, x6, x9
    li   x8, 300
    sw   x6, REQ(x5)
    PAD  16, 0
    AT 0
    lw   x15, 0(x12)
    AT 0
    addi x20, x20, 1
    AT 1
    div  x16, x13, x14
    AT 1
    addi x20, x20, 1
    AT 2
    lw   x17, 64(x12)
    AT 2
    add  x18, x17, x15
    AT 2
    addi x20, x20, 1
    AT 3
    fence.i
    AT 3
    addi x20, x20, 1
    AT 4
    csrw mscratch, x20
    AT 4
    addi x20, x20, 1
    AT 5
    sfence.vma
    AT 5
    addi x20, x20, 1
    AT 6
    mret
    j    fail
pulse_mret:
    AT 6
    addi x20, x20, 1
pulse_spin:
    AT 7
    addi x8, x8, -1
    AT 7
    bnez x8, pulse_spin
    li   x9, 7
    bne  x20, x9, fail
    li   x9, 14
    bne  x18, x9, fail
    li   x9, 142
    bne  x16, x9, fail
    lw   x23, R_COUNT(x7)
#ifdef STRICT
    beqz x23, fail
#else
    beqz x23, second
#endif
    CHECK_ENTRY 1, 3
second:
    sw   x0, REQ(x5)
    AT 7
    li   x8, 1000
second_wait:
    AT 7
    lw   x9, R_COUNT(x7)
    AT 7
    addi x8, x8, -1
    AT 7
    beqz x8, fail
    AT 7
    beq  x9, x23, second_wait
    addi x24, x23, 1
    li   x25, 3
    jal  x31, check_entry
    j    pass
#include "halt_rom.inc"
