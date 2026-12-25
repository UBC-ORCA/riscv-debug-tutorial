#DBG-DMODE-08: counters in Debug Mode
#dcsr.stopcount must stay 0 when written, and mcycle must keep counting
#minstret is measured over the same code in the program and in the ROM, the two counts must match
#A mismatch means minstret does not count debug ROM instructions, which the spec also allows only with stopcount = 1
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

#mcycle change in x\cyc, minstret change in x\ins
    .macro measure cyc, ins
    csrr x5, mcycle
    csrr x6, minstret
    li   x7, 50
7:
    addi x7, x7, -1
    bnez x7, 7b
    csrr \ins, minstret
    csrr \cyc, mcycle
    sub  \cyc, \cyc, x5
    sub  \ins, \ins, x6
    .endm

    la   x5, fail
    csrw mtvec, x5
    measure x10, x11
    li   x5, 100
    bltu x11, x5, fail
    csrr x14, mcycle
    csrr x15, minstret
    request_halt
    wait_halt 1
    csrr x16, mcycle
    csrr x17, minstret
#Both advanced across the halt by at least what the ROM measured
    sub  x16, x16, x14
    bltu x16, x12, fail
    sub  x17, x17, x15
    bltu x17, x13, fail
    li   x5, 100
    bltu x12, x5, fail
    bne  x13, x11, fail
    j    pass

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
    li   x5, 0x600
    csrs CSR_DCSR, x5
    csrr x6, CSR_DCSR
    and  x6, x6, x5
    bnez x6, rom_fail
    measure x12, x13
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

