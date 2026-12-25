#DBG-STEP-11, 12, 14 with address translation on, in S-mode or U-mode
#0x80000000 and 0x60000000 are identity mapped, 0x40000000 is not mapped
#include "step_common.inc"
    .equ BAD_VA, 0x40000000
    .section .text
    .globl _start
_start:
    la   x5, handler
    csrw mtvec, x5
    la   x5, page_table
    srli x5, x5, 12
    li   x6, 0x80000000
    or   x5, x5, x6
    csrw satp, x5
    sfence.vma
    li   x5, 0x1800
    csrc mstatus, x5
    li   x5, MODE << 11
    csrs mstatus, x5
    la   x5, lower
    csrw mepc, x5
    mret
lower:
    .set PRV, MODE
    START

    .macro RETURN_TO label
    lui  x29, %hi(\label)
    N
    addi x29, x29, %lo(\label)
    N
    .endm

body:
    lui  x21, %hi(BAD_VA)
    N
#Load and store page faults, found after issue
    RETURN_TO r1
f1: lw   x22, 8(x21)
    TRAP 13, f1, BAD_VA + 8
r1: N
    RETURN_TO r2
f2: sw   x22, 12(x21)
    TRAP 15, f2, BAD_VA + 12
r2: N
    RETURN_TO r3
f3: ecall
    TRAP 8 + MODE, f3, 0
r3: N
#M-mode CSR read, found after issue. Not mret, see bug_mret_in_smode.S
    RETURN_TO r4
f4: csrr x22, mstatus
    TRAP 2, f4, 0x30002b73
r4: N
    RETURN_TO r5
#DBG-STEP-14: the jump steps normally with no trap, mcause is still from the CSR read
    jr   x21
    ROW  BAD_VA, CAUSE_STEP, 2
    TRAP 12, BAD_VA, BAD_VA
r5: N
    addi x20, x0, 1
    FINISH 5
    PASS_FAIL
    HANDLER
    DEBUG_ROM
rom_init:
    jr   x9
    .org 0x2000
page_table:
    .org 0x2600
    .word 0x180000c7 | PTE_U
    .org 0x2800
    .word 0x200000cf | PTE_U
    .org 0x3000
