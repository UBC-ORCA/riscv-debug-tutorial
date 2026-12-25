#DBG-STEP-01: exactly one instruction per step
#The program runs in M-mode and is halted by the testbench before the stepped pass, set with +halt_cycle
#The debug ROM sets dcsr.step and steps every instruction from there through the stepped pass of step_block
#step_block is 16 independent addi with ready operands, already in the instruction cache, the fastest case to issue
#For each stepped block instruction dpc must move by exactly 4: a second instruction slipping through gives 8
#EXPECT_ENTRIES is the halt plus one entry per stepped instruction, so it depends on the halt cycle
#With no halt the ROM never runs, and the program must still pass

#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

#Debug CSRs, RISC-V Debug Spec v0.13.2
    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3

    .equ DELAY_COUNT,   20
    .equ BLOCK_LEN,     16
    .equ BLOCK_SUM,     136
    .equ DCSR_CAUSE_HALTREQ, 3
    .equ DCSR_CAUSE_STEP,    4
    .equ DCSR_STEP,     4

#Test program, M-mode
    .section .text
    .globl _start
_start:
#Run the block once unstepped, so it is in the instruction cache
    jal  x1, step_block
#The testbench halts the core somewhere in this loop
    li   x10, 0
    li   x11, DELAY_COUNT
delay_loop:
    addi x10, x10, 1
    bne  x10, x11, delay_loop
#Stepped pass through the block, the ROM tells it from the warm pass by x1
    jal  x1, step_block
stepped_return:
#Every block instruction wrote its register
    li   x5, 0
    add  x5, x5, x16
    add  x5, x5, x17
    add  x5, x5, x18
    add  x5, x5, x19
    add  x5, x5, x20
    add  x5, x5, x21
    add  x5, x5, x22
    add  x5, x5, x23
    add  x5, x5, x24
    add  x5, x5, x25
    add  x5, x5, x26
    add  x5, x5, x27
    add  x5, x5, x28
    add  x5, x5, x29
    add  x5, x5, x30
    add  x5, x5, x31
    li   x6, BLOCK_SUM
    bne  x5, x6, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop

fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

#Independent instructions, each only reads x0, so none waits on another
    .balign 64
step_block:
    addi x16, x0, 1
    addi x17, x0, 2
    addi x18, x0, 3
    addi x19, x0, 4
    addi x20, x0, 5
    addi x21, x0, 6
    addi x22, x0, 7
    addi x23, x0, 8
    addi x24, x0, 9
    addi x25, x0, 10
    addi x26, x0, 11
    addi x27, x0, 12
    addi x28, x0, 13
    addi x29, x0, 14
    addi x30, x0, 15
    addi x31, x0, 16
step_block_end:
    jalr x0, 0(x1)

#Debug ROM, HALT_ADDR and EXCEPTION_ADDR are 8 bytes apart
    .org 0x1000
debug_rom_halt:
    j    halt_handler
    nop
#No exception is expected in Debug Mode
debug_rom_exception:
    j    rom_fail

#The ROM only uses x5 and x6, stashed in dscratch0 and dscratch1
halt_handler:
    csrw CSR_DSCRATCH0, x5
    csrw CSR_DSCRATCH1, x6
    #dcsr.cause, bits 8:6
    csrr x5, CSR_DCSR
    srli x5, x5, 6
    andi x5, x5, 0x7
    li   x6, DCSR_CAUSE_HALTREQ
    beq  x5, x6, rom_halt_entry
    li   x6, DCSR_CAUSE_STEP
    bne  x5, x6, rom_fail
    #Step entry: if the stepped instruction was in step_block, dpc must be exactly 4 past it
    #Only the stepped pass is checked, a halt can land in the warm pass and step through it
    la   x6, stepped_return
    bne  x1, x6, rom_record
    la   x5, rom_prev_dpc
    lw   x5, 0(x5)
    la   x6, step_block
    bltu x5, x6, rom_record
    la   x6, step_block_end
    bgeu x5, x6, rom_record
    addi x5, x5, 4
    csrr x6, CSR_DPC
    bne  x5, x6, rom_fail
    la   x5, rom_checked
    lw   x6, 0(x5)
    addi x6, x6, 1
    sw   x6, 0(x5)
    j    rom_record

#Halt request: start stepping
rom_halt_entry:
    csrsi CSR_DCSR, DCSR_STEP

#Remember where this step starts
rom_record:
    csrr x6, CSR_DPC
    la   x5, rom_prev_dpc
    sw   x6, 0(x5)
    #At the end of the block every block instruction must have been checked, then stop stepping
    la   x5, step_block_end
    bne  x6, x5, rom_resume
    la   x5, stepped_return
    bne  x1, x5, rom_resume
    la   x5, rom_checked
    lw   x5, 0(x5)
    li   x6, BLOCK_LEN
    bne  x5, x6, rom_fail
    csrci CSR_DCSR, DCSR_STEP

rom_resume:
    csrr x5, CSR_DSCRATCH0
    csrr x6, CSR_DSCRATCH1
    dret

rom_fail:
    addi x0, x0, 0xF
rom_fail_loop:
    j    rom_fail_loop

#Debug ROM data
    .balign 64
rom_prev_dpc:
    .word 0
rom_checked:
    .word 0
