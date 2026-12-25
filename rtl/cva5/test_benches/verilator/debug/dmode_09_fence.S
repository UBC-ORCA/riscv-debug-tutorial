#DBG-DMODE-09: fence and fence.i in Debug Mode
#Both must complete and fall through to the next ROM instruction, still in Debug Mode
#The ROM then patches an instruction the program has already run, and fence.i makes the new one visible
#PARAM = 0 is the real test
#PARAM = 1 is a control that leaves out the fence.i, it is expected to FAIL because the stale instruction runs
#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3

    .equ DBG_REQ,       0x60000010
    .equ IRQ_SET,       0x60000014
    .equ IRQ_CLEAR,     0x60000018
    .equ PARAM,         0x60000020

#Request a halt after a delay, then wait until the debug ROM has run as entry number n
    .macro request_halt n
    li   x5, DBG_REQ
    li   x6, 60
    sw   x6, 0(x5)
    lw   x6, PARAM-DBG_REQ(x5)
    .endm
    .macro wait_halt n
    li   x18, 3000
    li   x19, \n
9:
    beq  x20, x19, 8f
    addi x18, x18, -1
    bnez x18, 9b
    j    fail
8:
    .endm

    .section .text
    .globl _start
_start:
    li   x20, 0

    .equ ROM_ENTRIES, 1
    la   x5, fail
    csrw mtvec, x5
    li   x14, 0
    jal  x1, patch_site
    li   x5, 1
    bne  x14, x5, fail
    request_halt
    wait_halt 1
    jal  x1, patch_site
    li   x5, 2
    bne  x14, x5, fail
    j    pass

    .balign 64
patch_site:
    addi x14, x0, 1
    ret
    .balign 64

pass:
    la   x5, rom_count
    lw   x5, 0(x5)
    li   x6, ROM_ENTRIES
    bne  x5, x6, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

#Debug ROM, HALT_ADDR and EXCEPTION_ADDR are 8 bytes apart
    .org 0x1000
debug_rom_halt:
    j    halt_handler
    nop
debug_rom_exception:

    j    rom_fail

halt_handler:
    csrr x22, CSR_DCSR
    csrr x23, CSR_DPC
    li   x21, 0
    fence
    addi x21, x21, 1
    csrr x5, CSR_DCSR
    bne  x5, x22, rom_fail
    fence.i
    addi x21, x21, 1
    csrr x5, CSR_DCSR
    bne  x5, x22, rom_fail
    csrr x5, CSR_DPC
    bne  x5, x23, rom_fail
    li   x5, 2
    bne  x21, x5, rom_fail
    la   x5, patch_site
    la   x6, patch_word
    lw   x6, 0(x6)
    sw   x6, 0(x5)
    li   x5, PARAM
    lw   x5, 0(x5)
    bnez x5, rom_skip_fence
    fence.i
rom_skip_fence:
#Count the entry in memory and hand the count to the program in x20
rom_done:
    la   x5, rom_count
    lw   x6, 0(x5)
    addi x6, x6, 1
    sw   x6, 0(x5)
    mv   x20, x6
    dret

rom_fail:
    addi x0, x0, 0xF
rom_fail_loop:
    j    rom_fail_loop

    .balign 64
rom_count:
    .word 0

patch_word:
    addi x14, x0, 2
