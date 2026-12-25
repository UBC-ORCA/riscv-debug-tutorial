#DBG-EBRK-04: ebreak inside Debug Mode
#The program runs in U-mode and is halted by the testbench during user_loop, set with +halt_cycle
#The debug ROM acts as a Debug Module running the Program Buffer 3 times, each ending in ebreak
#The first run has dcsr.ebreakm = 0 and the other two have dcsr.ebreakm = 1
#Each ebreak must return to HALT_ADDR without changing dcsr, dpc or the trap CSRs
#Then dret must resume the program at dpc, still in U-mode
#With no halt the ROM never runs, and the program must still pass

#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

#Debug CSRs, RISC-V Debug Spec v0.13.2
    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3

    .equ LOOP_COUNT,    200
    .equ PROGBUF_RUNS,  3
    .equ LOAD_MAGIC,    0x12345678
    .equ CAUSE_ILLEGAL, 2
    .equ DCSR_CAUSE_HALTREQ, 3
    .equ DCSR_EBREAKM,  0x8000

#Test program, M-mode setup
    .section .text
    .globl _start
_start:
    la   x5, trap_handler
    csrw mtvec, x5
    #mstatus.MPP = U, so mret drops to U-mode
    li   x5, 0x1800
    csrc mstatus, x5
    la   x5, user_code
    csrw mepc, x5
    mret

#Test program, U-mode
user_code:
    li   x10, 0
    li   x11, LOOP_COUNT
#The testbench halts the core somewhere in this loop
user_loop:
    addi x10, x10, 1
    bne  x10, x11, user_loop
#Reading an M-mode CSR must trap if we are still in U-mode
#If dret wrongly resumed in M-mode, this succeeds and the test fails
user_check:
    csrr x12, mstatus
    j    fail

#M-mode trap handler: the only expected trap is the illegal access at user_check
trap_handler:
    csrr x5, mcause
    li   x6, CAUSE_ILLEGAL
    bne  x5, x6, fail
    csrr x5, mepc
    la   x6, user_check
    bne  x5, x6, fail
    #The loop must have run to the end, so x10 and x11 survived the halt
    bne  x10, x11, fail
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
#An ebreak in Debug Mode must go to HALT_ADDR, never here
debug_rom_exception:
    j    rom_fail

halt_handler:
    #Stash x5 and x6 first, every other register is saved below
    csrw CSR_DSCRATCH0, x5
    csrw CSR_DSCRATCH1, x6
    la   x5, rom_count
    lw   x6, 0(x5)
    bnez x6, rom_reentry

#First entry: save the program's registers, and record the CSRs every ebreak must leave alone
#These csrr would trap to debug_rom_exception if Debug Mode were not running at M
rom_first_entry:
    la   x5, rom_save
    sw   x8, 0(x5)
    sw   x7, 4(x5)
    sw   x28, 8(x5)
    csrr x6, CSR_DSCRATCH0
    sw   x6, 12(x5)
    csrr x6, CSR_DSCRATCH1
    sw   x6, 16(x5)
    la   x5, rom_entry
    csrr x6, CSR_DCSR
    sw   x6, 0(x5)
    csrr x6, CSR_DPC
    sw   x6, 4(x5)
    csrr x6, mepc
    sw   x6, 8(x5)
    csrr x6, mcause
    sw   x6, 12(x5)
    csrr x6, mtval
    sw   x6, 16(x5)
    csrr x6, mstatus
    sw   x6, 20(x5)
    j    rom_progbuf

#Back from a Program Buffer ebreak
rom_reentry:
    #The load before the ebreak must have finished
    li   x7, LOAD_MAGIC
    bne  x8, x7, rom_fail
    #dcsr, dpc and the trap CSRs must match what was recorded on the first entry
    #dcsr.ebreakm is left out, the ROM itself sets it
    la   x5, rom_entry
    csrr x6, CSR_DCSR
    lw   x7, 0(x5)
    xor  x6, x6, x7
    li   x7, ~DCSR_EBREAKM
    and  x6, x6, x7
    bnez x6, rom_fail
    csrr x6, CSR_DPC
    lw   x7, 4(x5)
    bne  x6, x7, rom_fail
    csrr x6, mepc
    lw   x7, 8(x5)
    bne  x6, x7, rom_fail
    csrr x6, mcause
    lw   x7, 12(x5)
    bne  x6, x7, rom_fail
    csrr x6, mtval
    lw   x7, 16(x5)
    bne  x6, x7, rom_fail
    csrr x6, mstatus
    lw   x7, 20(x5)
    bne  x6, x7, rom_fail
    #After PROGBUF_RUNS runs, resume
    la   x5, rom_count
    lw   x6, 0(x5)
    li   x7, PROGBUF_RUNS
    beq  x6, x7, rom_resume

#Program Buffer: one load, then ebreak, as a Debug Module would run it
#In Debug Mode the ebreak must re-enter HALT_ADDR whatever dcsr.ebreakm is
#dcsr.ebreakm is 0 out of reset for the first run, then set for the other runs
rom_progbuf:
    la   x5, rom_count
    lw   x6, 0(x5)
    addi x6, x6, 1
    sw   x6, 0(x5)
    li   x7, 1
    beq  x6, x7, rom_progbuf_run
    li   x7, DCSR_EBREAKM
    csrs CSR_DCSR, x7
rom_progbuf_run:
    la   x8, rom_load_value
    lw   x8, 0(x8)
    ebreak

#The first entry must have been a halt request from U-mode
rom_resume:
    la   x5, rom_entry
    lw   x6, 0(x5)
    #dcsr.prv, bits 1:0, U = 0
    andi x7, x6, 0x3
    bnez x7, rom_fail
    #dcsr.cause, bits 8:6
    srli x7, x6, 6
    andi x7, x7, 0x7
    li   x28, DCSR_CAUSE_HALTREQ
    bne  x7, x28, rom_fail
    #The last runs must really have had dcsr.ebreakm set, then clear it before resuming
    csrr x7, CSR_DCSR
    li   x28, DCSR_EBREAKM
    and  x7, x7, x28
    beqz x7, rom_fail
    csrc CSR_DCSR, x28
    #Restore the program's registers, x5 last
    la   x5, rom_save
    lw   x8, 0(x5)
    lw   x7, 4(x5)
    lw   x28, 8(x5)
    lw   x6, 16(x5)
    lw   x5, 12(x5)
    dret

rom_fail:
    addi x0, x0, 0xF
rom_fail_loop:
    j    rom_fail_loop

#Debug ROM data
    .balign 64
rom_count:
    .word 0
rom_load_value:
    .word LOAD_MAGIC
#Program registers: x8, x7, x28, x5, x6
rom_save:
    .space 20
#CSRs on first entry: dcsr, dpc, mepc, mcause, mtval, mstatus
rom_entry:
    .space 24
