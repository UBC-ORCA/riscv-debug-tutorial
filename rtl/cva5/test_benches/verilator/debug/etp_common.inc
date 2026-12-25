//Shared framework for the ebreak, trigger and priority tests
//The debug ROM logs every debug entry, then applies the next row of the script table and resumes
//The program compares the log with the expect table and the trap log with the trap table
//A debug entry that is missing, extra or has the wrong dcsr, dpc or marker x20 fails the test
//On a failure x31 holds the number of the check that failed

    .option norelax
    .equ CSR_TSELECT,   0x7a0
    .equ CSR_TDATA1,    0x7a1
    .equ CSR_TDATA2,    0x7a2
    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2

    .equ STEP,    0x4
    .equ EBREAKU, 0x1000
    .equ EBREAKS, 0x2000
    .equ EBREAKM, 0x8000
    .equ TRIG_ON,  0x2800105c
    .equ TRIG_OFF, 0x28001058
    .equ ANY, 0xffffffff
    .equ PRV_U, 0
    .equ PRV_S, 1
    .equ PRV_M, 3
    .equ DBG_REQ,  0x60000010
    .equ BOTH_REQ, 0x6000001c
    .equ PARAM,    0x60000020
    .equ PULSE_LONG, 0x00ff0000
    .equ REQ_PARAM, 0xffffffff
    .equ LOG_WORDS, 8

//dcsr enables and step, tdata1, tdata2, new dpc or 0, request value or 0, request address
.macro SCRIPT dcsr=0, tdata1=TRIG_OFF, tdata2=0, dpc=0, req=0, reqaddr=DBG_REQ
    .word \dcsr, \tdata1, \tdata2, \dpc, \req, \reqaddr
.endm
//cause, prv, dpc or ANY, marker x20 or ANY
.macro EXPECT cause, prv, dpc=ANY, x20=ANY
    .word \cause, \prv, \dpc, \x20
.endm
//mcause, mepc
.macro TRAP cause, mepc
    .word \cause, \mepc
.endm

.macro SETUP
    .section .text
    .globl _start
_start:
    la   x5, trap_handler
    csrw mtvec, x5
    li   x17, 0
    li   x20, 0
.endm

//Request a halt and wait until the ROM has handled one more entry
.macro HALT
    la   x10, rom_count
    lw   x11, 0(x10)
    li   x12, DBG_REQ
    sw   x0, 0(x12)
9:  lw   x13, 0(x10)
    beq  x13, x11, 9b
.endm

.macro ENTER prv
    li   x10, 0x1800
    csrc mstatus, x10
    li   x10, \prv<<11
    csrs mstatus, x10
    la   x10, 8f
    csrw mepc, x10
    mret
8:
.endm
.macro TO_M
    li   x17, 1
    ecall
.endm

.macro FINISH
    j    check_all
.endm

.macro FRAMEWORK
    .balign 4
trap_handler:
    csrw mscratch, x5
    la   x5, trap_save
    sw   x6, 0(x5)
    sw   x7, 4(x5)
    beqz x17, 1f
    li   x17, 0
    csrr x7, mepc
    addi x7, x7, 4
    la   x6, 2f
    csrw mepc, x6
    li   x6, 0x1800
    csrs mstatus, x6
    sw   x7, 8(x5)
    mret
2:  la   x5, trap_save
    lw   x6, 0(x5)
    lw   x7, 4(x5)
    lw   x5, 8(x5)
    jr   x5
1:  la   x6, trap_count
    lw   x7, 0(x6)
    addi x7, x7, 1
    sw   x7, 0(x6)
    slli x7, x7, 3
    add  x6, x6, x7
    csrr x7, mcause
    sw   x7, -4(x6)
    csrr x7, mepc
    sw   x7, 0(x6)
    addi x7, x7, 4
    csrw mepc, x7
    lw   x6, 0(x5)
    lw   x7, 4(x5)
    csrr x5, mscratch
    mret

check_all:
    la   x5, rom_count
    lw   x6, 0(x5)
    la   x7, expect
    la   x8, expect_end
    sub  x9, x8, x7
    srli x9, x9, 4
    li   x31, 1
    bne  x6, x9, fail
    la   x5, rom_log
1:  beq  x7, x8, 2f
    lw   x10, 0(x5)
    lw   x11, 0(x7)
    srli x12, x10, 6
    andi x12, x12, 7
    li   x31, 2
    bne  x12, x11, fail
    lw   x11, 4(x7)
    andi x12, x10, 3
    li   x31, 3
    bne  x12, x11, fail
    li   x13, -1
    lw   x10, 4(x5)
    lw   x11, 8(x7)
    li   x31, 4
    beq  x11, x13, 3f
    bne  x10, x11, fail
3:  lw   x10, 8(x5)
    lw   x11, 12(x7)
    li   x31, 5
    beq  x11, x13, 4f
    bne  x10, x11, fail
4:  addi x5, x5, LOG_WORDS * 4
    addi x7, x7, 16
    j    1b
2:  la   x5, trap_count
    lw   x6, 0(x5)
    la   x7, traps
    la   x8, traps_end
    sub  x9, x8, x7
    srli x9, x9, 3
    li   x31, 6
    bne  x6, x9, fail
    addi x5, x5, 4
1:  beq  x7, x8, pass
    lw   x10, 0(x5)
    lw   x11, 0(x7)
    li   x31, 7
    bne  x10, x11, fail
    lw   x10, 4(x5)
    lw   x11, 4(x7)
    li   x31, 8
    bne  x10, x11, fail
    addi x5, x5, 8
    addi x7, x7, 8
    j    1b
pass:
    addi x0, x0, 0xA
1:  j    1b
fail:
    addi x0, x0, 0xF
1:  j    1b

    .org 0x1000
debug_rom_halt:
    j    rom_entry
    nop
debug_rom_exception:
    addi x0, x0, 0xF
1:  j    1b

rom_entry:
    csrw CSR_DSCRATCH0, x5
    la   x5, rom_save
    sw   x6, 0(x5)
    sw   x7, 4(x5)
    sw   x8, 8(x5)
    //Row offset in the log and in the script
    la   x5, rom_count
    lw   x6, 0(x5)
rom_stall:
    addi x7, x6, 1
    sw   x7, 0(x5)
    slli x7, x6, 5
    la   x8, rom_log
    add  x8, x8, x7
    csrr x7, CSR_DCSR
    sw   x7, 0(x8)
    csrr x7, CSR_DPC
    sw   x7, 4(x8)
    sw   x20, 8(x8)
    csrr x7, mcause
    sw   x7, 12(x8)
    csrr x7, mepc
    sw   x7, 16(x8)
    //Past the end of the script nothing is armed, so an unexpected entry cannot loop
    slli x7, x6, 4
    slli x6, x6, 3
    add  x7, x7, x6
    la   x6, script
    add  x7, x6, x7
    la   x6, script_end
    bltu x7, x6, 1f
    la   x7, script_none
1:  lw   x6, 0(x7)
    li   x5, EBREAKM | EBREAKS | EBREAKU | STEP
    csrc CSR_DCSR, x5
    csrs CSR_DCSR, x6
    //tselect past the last trigger must read back as the last trigger
    li   x5, 5
    csrw CSR_TSELECT, x5
    csrr x5, CSR_TSELECT
    sw   x5, 28(x8)
    lw   x6, 8(x7)
    csrw CSR_TDATA2, x6
    lw   x6, 4(x7)
    csrw CSR_TDATA1, x6
    csrr x6, CSR_TDATA1
    sw   x6, 20(x8)
    csrr x6, CSR_TDATA2
    sw   x6, 24(x8)
    lw   x6, 12(x7)
    beqz x6, 2f
    csrw CSR_DPC, x6
    //With no new dpc in the script, resume past an ebreak that entered Debug Mode
2:  csrr x6, CSR_DCSR
    srli x6, x6, 6
    andi x6, x6, 7
    addi x6, x6, -1
    bnez x6, 2f
    lw   x6, 12(x7)
    bnez x6, 2f
    csrr x6, CSR_DPC
    addi x6, x6, 4
    csrw CSR_DPC, x6
    //Outlast any request pulse still high from before this entry
2:  li   x6, 200
3:  addi x6, x6, -1
    bnez x6, 3b
    lw   x6, 16(x7)
    beqz x6, 5f
    li   x5, -1
    bne  x6, x5, 4f
    li   x6, PARAM
    lw   x6, 0(x6)
    li   x5, 0x00280000
    or   x6, x6, x5
4:  lw   x5, 20(x7)
    sw   x6, 0(x5)
5:  la   x5, rom_save
    lw   x6, 0(x5)
    lw   x7, 4(x5)
    lw   x8, 8(x5)
    csrr x5, CSR_DSCRATCH0
    dret

    .balign 64
rom_count:  .word 0
rom_save:   .space 12
script_none: .word 0, TRIG_OFF, 0, 0, 0, 0
trap_save:  .space 12
    .balign 64
rom_log:    .space LOG_WORDS * 4 * 24
trap_count: .word 0
trap_log:   .space 256
.endm
