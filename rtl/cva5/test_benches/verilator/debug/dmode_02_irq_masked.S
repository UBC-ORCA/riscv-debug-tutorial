#DBG-DMODE-02: interrupts are masked in Debug Mode
#The debug ROM raises the external interrupt PARAM cycles later, with mie.meie and mstatus.mie set
#It must stay pending without being taken for the whole ROM, and be taken only after dret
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

    la   x5, trap_handler
    csrw mtvec, x5
    li   x21, 0
    li   x5, MEI
    csrw mie, x5
    csrsi mstatus, 8
    request_halt
    wait_halt 1
#The interrupt must have been taken once after the ROM finished
    li   x6, 3000
irq_wait:
    bnez x21, irq_seen
    addi x6, x6, -1
    bnez x6, irq_wait
    j    fail
irq_seen:
    li   x5, 1
    bne  x21, x5, fail
    j    pass

    .balign 4
trap_handler:
    csrr x28, mcause
    li   x29, 0x8000000B
    bne  x28, x29, fail
    #x20 is set by the last ROM instructions
    li   x29, 1
    bne  x20, x29, fail
    addi x21, x21, 1
    li   x28, IRQ_CLEAR
    sw   x0, 0(x28)
    li   x30, MEI
irq_drain:
    csrr x28, mip
    and  x28, x28, x30
    bnez x28, irq_drain
    mret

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
    csrr x22, mepc
    csrr x23, mcause
    csrr x24, mstatus
    andi x5, x24, 8
    beqz x5, rom_fail
    li   x5, PARAM
    lw   x6, 0(x5)
    li   x5, IRQ_SET
    sw   x6, 0(x5)
#A mix of ALU, divide, load and CSR instructions for the interrupt to land on
    li   x7, 60
rom_work:
    la   x5, rom_count
    lw   x5, 0(x5)
    bnez x5, rom_fail
    div  x5, x7, x24
    csrr x5, mscratch
    addi x7, x7, -1
    bnez x7, rom_work
#Wait until it is really pending
    li   x7, 1000
    li   x6, MEI
rom_pending:
    csrr x5, mip
    and  x5, x5, x6
    bnez x5, rom_is_pending
    addi x7, x7, -1
    bnez x7, rom_pending
    j    rom_fail
rom_is_pending:
    nop
    nop
    nop
    bnez x21, rom_fail
    csrr x5, mepc
    bne  x5, x22, rom_fail
    csrr x5, mcause
    bne  x5, x23, rom_fail
    csrr x5, mstatus
    bne  x5, x24, rom_fail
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

