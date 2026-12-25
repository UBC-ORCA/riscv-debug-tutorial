#Bug reproducer, no debug entry: mret in S-mode must raise an illegal instruction exception
    .option norelax
    .section .text
    .globl _start
_start:
    la   x5, handler
    csrw mtvec, x5
    li   x5, 0x1800
    csrc mstatus, x5
    li   x5, 0x800
    csrs mstatus, x5
    la   x5, smode
    li   x7, 0
    csrw mepc, x5
    mret
smode:
    la   x5, fail
#mepc still holds smode, so a mret that is not trapped comes back here with x7 = 1
    bnez x7, fail
    li   x7, 1
f1: mret
    j    fail
    .balign 4
handler:
    csrr x5, mcause
    li   x6, 2
    bne  x5, x6, fail
    csrr x5, mepc
    la   x6, f1
    bne  x5, x6, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop
    .org 0x1000
debug_rom_halt:
    j    fail
    nop
debug_rom_exception:
    j    fail
