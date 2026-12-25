#DBG-DRET-02, DBG-DRET-03 and DBG-DRET-05
#First a halt at a cycle set by PARAM and a plain dret: a counting loop must not lose or repeat an instruction
#Then the ROM writes dpc to each of 8 slots of a row of addi, and exactly the slots from dpc on must run
#Last, dpc points at a dcsr read, which is illegal only if debug mode is off for the first instruction
    .equ EXPECT_ENTRIES, 10
    .equ LOOPS, 200

#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

    .equ CSR_TSELECT,   0x7a0
    .equ CSR_TDATA1,    0x7a1
    .equ CSR_TDATA2,    0x7a2
    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ TB_DBG_REQ,    0x60000010
    .equ TB_IRQ,        0x60000014
    .equ TB_IRQ_CLEAR,  0x60000018
    .equ TB_PARAM,      0x60000020
    .equ CAUSE_EBREAK,  1
    .equ CAUSE_TRIGGER, 2
    .equ CAUSE_HALTREQ, 3
    .equ CAUSE_STEP,    4
    .equ DCSR_STEP,     0x4
    .equ DCSR_EBREAKS_ALL, 0xb000
    .equ PRV_M,         3
    .equ PRV_S,         1
    .equ PRV_U,         0

#Register use: x24 to x31 belong to the debug ROM, the program never uses them
#x20 is the privilege the program runs at, x23 is where the trap handler continues

#Select what the debug ROM does on its next entry
    .macro set_action act
    la   x5, \act
    la   x6, rom_action
    sw   x5, 0(x6)
    .endm
#Drop to privilege x20 at an address, x23 gets the continuation after the next trap
    .macro run_at target, continue
    la   x23, \continue
    la   x5, \target
    j    enter_priv
    .endm
#Debug ROM: check dcsr.cause, and dcsr.prv against x20
    .macro expect_entry cause
    srli x29, x27, 6
    andi x29, x29, 0x7
    li   x30, \cause
    bne  x29, x30, rom_fail
    andi x29, x27, 0x3
    bne  x29, x20, rom_fail
    .endm
    .macro rom_next act
    la   x25, \act
    la   x26, rom_action
    sw   x25, 0(x26)
    .endm
    .macro rom_goto target
    la   x25, \target
    csrw CSR_DPC, x25
    dret
    .endm

    .section .text
    .globl _start
_start:
    la   x5, trap_handler
    csrw mtvec, x5
    csrw medeleg, x0
    csrw mideleg, x0
    li   x20, PRV_M
    li   x12, 0
    j    main

#Records the trap, then continues in M-mode at x23
    .balign 4
trap_handler:
    csrr x7, mcause
    csrr x8, mepc
    csrr x9, mstatus
    srli x9, x9, 11
    andi x9, x9, 0x3
    jr   x23

enter_priv:
    li   x6, 0x1800
    csrc mstatus, x6
    slli x6, x20, 11
    csrs mstatus, x6
    csrw mepc, x5
    mret

#Requests a halt, then loops until the debug ROM moves dpc
spin:
    li   x10, TB_DBG_REQ
    li   x11, 20
    lw   x13, TB_PARAM - TB_DBG_REQ(x10)
    add  x11, x11, x13
    sw   x11, 0(x10)
spin_loop:
    addi x12, x12, 1
spin_jump:
    j    spin_loop
spin_end:

main:
    set_action act_plain
    li   x10, TB_DBG_REQ
    lw   x11, TB_PARAM - TB_DBG_REQ(x10)
    li   x16, 0
    li   x17, 0
    li   x18, LOOPS
    sw   x11, 0(x10)
count_loop:
    addi x16, x16, 1
    addi x17, x17, 3
    bne  x16, x18, count_loop
    li   x5, LOOPS * 3
    bne  x17, x5, fail
    la   x5, rom_count
    lw   x6, 0(x5)
    li   x5, 1
    bne  x5, x6, fail

    li   x19, 0
next_slot:
    li   x16, 0
    set_action act_slot
    j    spin
    .balign 32
slots:
    addi x16, x16, 0x01
    addi x16, x16, 0x02
    addi x16, x16, 0x04
    addi x16, x16, 0x08
    addi x16, x16, 0x10
    addi x16, x16, 0x20
    addi x16, x16, 0x40
    addi x16, x16, 0x80
    #Slots before dpc must not run
    li   x5, 0xff
    sll  x5, x5, x19
    andi x5, x5, 0xff
    bne  x16, x5, fail
    addi x19, x19, 1
    li   x5, 8
    bne  x19, x5, next_slot

    la   x23, after_dcsr
    set_action act_dcsr
    j    spin
dcsr_site:
    csrr x14, CSR_DCSR
    j    fail
after_dcsr:
    li   x5, 2
    bne  x7, x5, fail
    la   x5, dcsr_site
    bne  x8, x5, fail

check_count:
    la   x5, rom_count
    lw   x6, 0(x5)
    li   x5, EXPECT_ENTRIES
    bne  x5, x6, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

#Debug ROM
#The first instruction is an M-mode CSR access, so it faults if entry did not switch to M
    .org 0x1000
debug_rom_halt:
    csrw mscratch, x24
    j    halt_handler
debug_rom_exception:
    j    rom_fail

halt_handler:
    la   x25, rom_count
    lw   x26, 0(x25)
    addi x26, x26, 1
    sw   x26, 0(x25)
    csrr x27, CSR_DCSR
    csrr x28, CSR_DPC
    la   x25, rom_action
    lw   x26, 0(x25)
    jr   x26

rom_fail:
    addi x0, x0, 0xF
rom_fail_loop:
    j    rom_fail_loop

act_plain:
    expect_entry CAUSE_HALTREQ
    rom_next rom_fail
    dret
act_slot:
    expect_entry CAUSE_HALTREQ
    rom_next rom_fail
    la   x25, slots
    slli x26, x19, 2
    add  x25, x25, x26
    csrw CSR_DPC, x25
    csrr x26, CSR_DPC
    bne  x25, x26, rom_fail
    dret
act_dcsr:
    expect_entry CAUSE_HALTREQ
    rom_next rom_fail
    rom_goto dcsr_site

    .balign 64
rom_count:
    .word 0
rom_action:
    .word rom_fail
