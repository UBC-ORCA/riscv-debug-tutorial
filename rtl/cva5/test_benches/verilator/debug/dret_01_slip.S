#DBG-DRET-01: nothing after an illegal dret may run, even when it can issue on the next cycle
#PARAM picks the case: 0 dret in M, 1 dret in S, 2 dret in U, 3 mret in U, 4 sret in U
#mret and sret use the same illegal instruction path in gc_unit, without any debug logic
#Each case runs twice, so the second pass finds the instructions in the I-cache
    .equ EXPECT_ENTRIES, 0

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

    .balign 32
dret_site:
    dret
    addi x16, x16, 1
    addi x16, x16, 1
    j    dret_site_end
    .balign 32
mret_site:
    mret
    addi x16, x16, 1
    addi x16, x16, 1
    j    dret_site_end
    .balign 32
sret_site:
    sret
    addi x16, x16, 1
    addi x16, x16, 1
dret_site_end:
    j    fail

main:
    li   x10, TB_PARAM
    lw   x18, 0(x10)
    la   x21, dret_site
    li   x20, PRV_M
    beqz x18, selected
    li   x20, PRV_S
    li   x5, 1
    beq  x18, x5, selected
    li   x20, PRV_U
    li   x5, 2
    beq  x18, x5, selected
    la   x21, mret_site
    li   x5, 3
    beq  x18, x5, selected
    la   x21, sret_site
selected:
    li   x16, 0
    li   x19, 2
again:
    la   x23, after_trap
    mv   x5, x21
    j    enter_priv
after_trap:
    li   x5, 2
    bne  x7, x5, fail
    bne  x8, x21, fail
    bne  x9, x20, fail
    bnez x16, fail
    addi x19, x19, -1
    bnez x19, again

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

    .balign 64
rom_count:
    .word 0
rom_action:
    .word rom_fail
