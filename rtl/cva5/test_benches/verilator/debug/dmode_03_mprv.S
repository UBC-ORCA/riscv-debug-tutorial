#DBG-DMODE-03: Debug Mode runs at M and ignores MPRV
#Translation is on with an empty page table, so a load made with U privilege page faults
#First halt from M with mprv = 1 and mpp = U: ROM loads and stores must work
#The same load outside Debug Mode, before and after the halt, must page fault
#Second halt from U: the ROM must be able to use M-mode CSRs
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

    .equ ROM_ENTRIES, 2
    .equ MPRV,        0x20000
    .equ MPP,         0x1800
    .equ MAGIC,       0x12345678

#The load at the label must page fault with mprv = 1 and mpp = U
    .macro load_must_fault
    li   x5, MPP
    csrc mstatus, x5
    li   x5, MPRV
    csrs mstatus, x5
    la   x14, test_data
    la   x31, 7f
    li   x8, 13
    lw   x15, 0(x14)
    j    fail
7:
    .endm

    la   x5, trap_handler
    csrw mtvec, x5
    la   x5, page_table
    srli x5, x5, 12
    li   x6, 0x80000000
    or   x5, x5, x6
    csrw satp, x5
    sfence.vma

    load_must_fault

    request_halt
    li   x5, MPP
    csrc mstatus, x5
    li   x5, MPRV
    csrs mstatus, x5
    wait_halt 1
    li   x5, MPRV
    csrr x6, mstatus
    and  x6, x6, x5
    beqz x6, fail
    csrc mstatus, x5

    load_must_fault

    li   x5, MPRV
    csrc mstatus, x5
    csrw satp, x0
    sfence.vma
    li   x5, MPP
    csrc mstatus, x5
    la   x5, u_code
    csrw mepc, x5
    mret
u_code:
    request_halt
    wait_halt 2
    la   x31, pass
    li   x8, 2
    csrr x5, mstatus
    j    fail

#The only expected trap is cause x8, continue at x31
    .balign 4
trap_handler:
    csrr x28, mcause
    bne  x28, x8, fail
    li   x8, 99
    jr   x31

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
    csrr x5, CSR_DCSR
    #dcsr.mprven, bit 4, is hardwired to 0
    andi x6, x5, 0x10
    bnez x6, rom_fail
    andi x5, x5, 3
    bnez x20, rom_second
    li   x6, 3
    bne  x5, x6, rom_fail
    #Prove the case: mprv = 1, mpp = U, translation on
    csrr x5, mstatus
    li   x6, MPRV | MPP
    and  x5, x5, x6
    li   x6, MPRV
    bne  x5, x6, rom_fail
    csrr x5, satp
    bgez x5, rom_fail
    la   x5, test_data
    lw   x6, 0(x5)
    li   x7, MAGIC
    bne  x6, x7, rom_fail
    sw   x7, 4(x5)
    lw   x6, 4(x5)
    bne  x6, x7, rom_fail
    j    rom_done
rom_second:
    bnez x5, rom_fail
    csrr x5, mstatus
    li   x6, MAGIC
    csrw mscratch, x6
    csrr x5, mscratch
    bne  x5, x6, rom_fail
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

test_data:
    .word MAGIC
    .word 0
    .balign 4096
page_table:
    .space 4096
