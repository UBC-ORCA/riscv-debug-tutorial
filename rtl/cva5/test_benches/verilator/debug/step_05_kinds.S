#DBG-STEP-03, 05, 08, 09: step every kind of instruction and check dpc after each one
#dpc is checked on every entry, so a halt before the stepped instruction issues also fails
#No instruction here traps, so any trap ends in fail
#include "step_common.inc"
    .section .text
    .globl _start
_start:
    la   x5, handler
    csrw mtvec, x5
    START

body:
    addi x10, x0, 5
    N
    beq  x10, x10, taken
    j    fail
taken:
    N
    bne  x10, x10, fail
    N
    jal  x11, jal_target
    j    fail
jal_target:
    N
    auipc x12, 0
    N
    addi x12, x12, 16
    N
    jalr x13, 0(x12)
    j    fail
    N
    lui  x14, %hi(data)
    N
    addi x14, x14, %lo(data)
    N
    lw   x15, 0(x14)
    N
    addi x15, x15, 1
    N
    sw   x15, 4(x14)
    N
    lw   x16, 4(x14)
    N
    mul  x16, x16, x10
    N
    div  x17, x16, x10
    N
    rem  x18, x16, x10
    N
#DBG-STEP-08
    wfi
    N
    fence
    N
#DBG-STEP-09
    fence.i
    N
    sfence.vma
    N
    csrw mscratch, x17
    N
    csrr x19, mscratch
    N
    lui  x20, 0x2
    N
    addi x20, x20, -2048
    N
    csrs mstatus, x20
    N
    lui  x21, %hi(mret_target)
    N
    addi x21, x21, %lo(mret_target)
    N
    csrw mepc, x21
    N
    mret
    j    fail
mret_target:
    N
    addi x22, x0, 3
    N
#Backward branch, taken twice, then not taken
loop:
    addi x22, x22, -1
loop_branch:
    bnez x22, loop
    ROW  loop_branch
    ROW  loop
    ROW  loop_branch
    ROW  loop
    ROW  loop_branch
    FINISH 0
    li   x5, 101
    bne  x15, x5, fail
    bne  x17, x5, fail
    bne  x19, x5, fail
    bnez x18, fail
    la   x5, jal_target
    addi x5, x5, -4
    bne  x11, x5, fail
    PASS_FAIL
    HANDLER
    DEBUG_ROM
rom_init:
    jr   x9
    .balign 64
    .space 1024
data:
    .word 100, 0
