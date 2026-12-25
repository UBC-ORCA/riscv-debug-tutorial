#DBG-STEP-11, 12, 14: step instructions that trap, in M-mode
#Each must write the trap CSRs, then halt at the first handler instruction before it runs
#include "step_common.inc"
    .equ BAD_FETCH, 0x10000000
    .section .text
    .globl _start
_start:
    la   x5, handler
    csrw mtvec, x5
    START

#x29 is where the handler returns
    .macro RETURN_TO label
    lui  x29, %hi(\label)
    N
    addi x29, x29, %lo(\label)
    N
    .endm

body:
    addi x20, x0, 0
    N
#Illegal instruction, DBG-STEP-12
    RETURN_TO r1
f1: .word 0xffffffff
    TRAP 2, f1, 0xffffffff
r1: N
    RETURN_TO r2
#Ecall, DBG-STEP-12
f2: ecall
    TRAP 11, f2, 0
r2: N
    RETURN_TO r3
#Ebreak with ebreakm = 0
f3: ebreak
    TRAP 3, f3, f3
r3: N
#Misaligned load and store
    addi x21, x0, 0x102
    N
    RETURN_TO r4
f4: lw   x22, 0(x21)
    TRAP 4, f4, 0x102
r4: N
    RETURN_TO r5
f5: sw   x22, 0(x21)
    TRAP 6, f5, 0x102
r5: N
#Misaligned jump target
    RETURN_TO r6
f6: jalr x0, 0(x21)
    TRAP 0, f6, 0x102
r6: N
#Debug CSR and dret outside debug mode, found after issue
    RETURN_TO r7
f7: csrr x22, CSR_DCSR
    TRAP 2, f7, 0x7b002b73
r7: N
    RETURN_TO r8
f8: dret
    TRAP 2, f8, 0x7b200073
r8: N
#DBG-STEP-14: the jump itself steps normally, the fetch fault is only taken on the next step
    lui  x23, %hi(BAD_FETCH)
    N
    RETURN_TO r9
    csrw mcause, x0
    N
    jr   x23
    ROW  BAD_FETCH, CAUSE_STEP, 0
    TRAP 1, BAD_FETCH, BAD_FETCH
r9: N
    addi x20, x20, 1
    FINISH 9
    li   x5, 1
    bne  x20, x5, fail
    PASS_FAIL
    HANDLER
    DEBUG_ROM
rom_init:
    jr   x9
