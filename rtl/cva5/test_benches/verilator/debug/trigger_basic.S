#DBG-TRIG-01: hardware breakpoint on an instruction that can issue at once
#The testbench halts the core during delay_loop, set with +halt_cycle
#On that first entry the debug ROM points trigger 0 at target_a, an addi with ready operands
#Each trigger hit must halt with dcsr.cause = 2, dpc = the target, and the target not yet run
#The ROM then moves the trigger to target_b, a jump target, and target_c, right after target_b
#After the hit on target_c the trigger is disabled, so the program trace matches the no-halt run
#Run with EXPECT_ENTRIES=4: the halt request plus 3 trigger hits

#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

#Debug and trigger CSRs, RISC-V Debug Spec v0.13.2
    .equ CSR_TSELECT,   0x7a0
    .equ CSR_TDATA1,    0x7a1
    .equ CSR_TDATA2,    0x7a2
    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3

#mcontrol: type 2, dmode 1, action 1 = enter debug mode, match 0 = equal, m 1, execute 1
    .equ TDATA1_EXEC_M,  0x28001044
    .equ TDATA1_EXECUTE, 0x4
#s and u read back as 1 when the mode exists, so they are masked out of the read back check
    .equ TDATA1_SU_MASK, 0x18
    .equ DCSR_CAUSE_TRIGGER, 2

    .equ LOOP_COUNT,    40
    .equ BASE,          100

#Test program, M-mode
    .section .text
    .globl _start
_start:
    li   x20, 0
    li   x22, 0
    li   x23, 0
    li   x21, BASE
    li   x10, 0
    li   x11, LOOP_COUNT
#The testbench halts the core somewhere in this loop
delay_loop:
    addi x10, x10, 1
    bne  x10, x11, delay_loop

#Independent ALU instructions, so nothing stalls target_a at issue
    addi x12, x0, 1
    addi x13, x0, 2
    addi x14, x0, 3
    addi x15, x0, 4
target_a:
    addi x20, x21, 1
    j    block_b
    addi x0, x0, 0xF

#target_b arrives fresh after the jump, target_c can issue the cycle after it
block_b:
target_b:
    addi x22, x21, 2
target_c:
    addi x23, x21, 3

#Every target ran exactly once after its trigger hit
    li   x29, BASE + 1
    bne  x20, x29, fail
    li   x29, BASE + 2
    bne  x22, x29, fail
    li   x29, BASE + 3
    bne  x23, x29, fail
    add  x29, x12, x13
    add  x29, x29, x14
    add  x29, x29, x15
    li   x28, 10
    bne  x29, x28, fail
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
#No exception is expected in Debug Mode
debug_rom_exception:
    j    rom_fail

halt_handler:
    #Stash x5 and x6, x7 goes to memory
    csrw CSR_DSCRATCH0, x5
    csrw CSR_DSCRATCH1, x6
    la   x5, rom_save
    sw   x7, 0(x5)
    la   x5, rom_count
    lw   x6, 0(x5)
    addi x6, x6, 1
    sw   x6, 0(x5)
    li   x7, 1
    beq  x6, x7, rom_halt_entry

#Every later entry must be a trigger hit
    csrr x5, CSR_DCSR
    srli x5, x5, 6
    andi x5, x5, 0x7
    li   x7, DCSR_CAUSE_TRIGGER
    bne  x5, x7, rom_fail
    li   x7, 2
    beq  x6, x7, rom_hit_a
    li   x7, 3
    beq  x6, x7, rom_hit_b
    li   x7, 4
    beq  x6, x7, rom_hit_c
    j    rom_fail

#First entry, the halt request: arm the trigger on target_a
rom_halt_entry:
    la   x5, target_a
    j    rom_arm

#Each hit: dpc is the target and the target has not written its destination yet
rom_hit_a:
    csrr x5, CSR_DPC
    la   x7, target_a
    bne  x5, x7, rom_fail
    bnez x20, rom_fail
    la   x5, target_b
    j    rom_arm

rom_hit_b:
    csrr x5, CSR_DPC
    la   x7, target_b
    bne  x5, x7, rom_fail
    bnez x22, rom_fail
    la   x5, target_c
    j    rom_arm

#Last hit: disable the trigger so the program runs on to the end
rom_hit_c:
    csrr x5, CSR_DPC
    la   x7, target_c
    bne  x5, x7, rom_fail
    bnez x23, rom_fail
    csrw CSR_TDATA1, x0
    csrr x5, CSR_TDATA1
    andi x5, x5, TDATA1_EXECUTE
    bnez x5, rom_fail
    j    rom_resume

#Point trigger 0 at the address in x5 as an M-mode execute breakpoint, then read it back
rom_arm:
    csrw CSR_TSELECT, x0
    csrw CSR_TDATA2, x5
    li   x6, TDATA1_EXEC_M
    csrw CSR_TDATA1, x6
    csrr x6, CSR_TDATA2
    bne  x5, x6, rom_fail
    csrr x6, CSR_TDATA1
    andi x6, x6, ~TDATA1_SU_MASK
    li   x7, TDATA1_EXEC_M
    bne  x6, x7, rom_fail

#Restore the program's registers, x5 last
rom_resume:
    la   x5, rom_save
    lw   x7, 0(x5)
    csrr x6, CSR_DSCRATCH1
    csrr x5, CSR_DSCRATCH0
    dret

rom_fail:
    addi x0, x0, 0xF
rom_fail_loop:
    j    rom_fail_loop

#Debug ROM data
    .balign 64
rom_count:
    .word 0
#Program register x7
rom_save:
    .space 4
