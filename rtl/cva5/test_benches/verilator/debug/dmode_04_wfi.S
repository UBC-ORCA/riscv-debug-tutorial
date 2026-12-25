#DBG-DMODE-04: wfi in Debug Mode is a nop
#Run with no interrupt enabled, with one enabled, and with one enabled and pending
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
    .equ MEI,         0x800
#mstatus.mie stays 0, so the interrupt is only ever pending
    la   x5, fail
    csrw mtvec, x5
    request_halt
    wait_halt 1
    li   x5, 4
    bne  x21, x5, fail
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
    li   x21, 0
    csrr x22, CSR_DCSR
    csrr x23, CSR_DPC
    csrr x24, mcycle
    wfi
    addi x21, x21, 1
    li   x5, MEI
    csrs mie, x5
    wfi
    addi x21, x21, 1
    wfi
    wfi
    addi x21, x21, 1
    csrr x25, mcycle
    sub  x25, x25, x24
    li   x6, 500
    bgtu x25, x6, rom_fail
    li   x6, IRQ_SET
    sw   x0, 0(x6)
    li   x7, 1000
rom_pending:
    csrr x6, mip
    and  x6, x6, x5
    bnez x6, rom_is_pending
    addi x7, x7, -1
    bnez x7, rom_pending
    j    rom_fail
rom_is_pending:
    wfi
    addi x21, x21, 1
    csrw mie, x0
    li   x6, IRQ_CLEAR
    sw   x0, 0(x6)
    csrr x5, CSR_DCSR
    bne  x5, x22, rom_fail
    csrr x5, CSR_DPC
    bne  x5, x23, rom_fail
    li   x5, 4
    bne  x21, x5, rom_fail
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

