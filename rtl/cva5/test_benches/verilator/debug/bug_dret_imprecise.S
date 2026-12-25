#Bug reproducer, no debug entry: an illegal dret outside debug mode must stop the next instruction
#gc_unit raises the exception one cycle after issue and does not hold issue in between
    .option norelax
    .section .text
    .globl _start
_start:
    la   x5, handler
    csrw mtvec, x5
    li   x10, 0
    li   x11, 0
#The first pass warms the caches
again:
    li   x10, 0
f1: dret
    addi x10, x10, 1
    j    fail
    .balign 4
handler:
    csrr x5, mcause
    li   x6, 2
    bne  x5, x6, fail
    csrr x5, mepc
    la   x6, f1
    bne  x5, x6, fail
#x10 is 1 if the instruction after dret ran
    bnez x10, fail
    addi x11, x11, 1
    li   x6, 3
    bne  x11, x6, again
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
