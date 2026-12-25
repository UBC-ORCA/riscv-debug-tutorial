#DBG-STEP-10: stepped ecall, does the step survive the trap
#The program runs in M-mode and is halted by the testbench after warm_ecall, set with +halt_cycle
#The debug ROM sets dcsr.step and steps the program one instruction at a time up to and through ecall_site
#EXPECT_ENTRIES is the halt plus one entry per stepped instruction, so it depends on the halt cycle
#The step entry after the ecall must have dcsr.cause = 4 and dpc = mtvec, with mepc = the ecall and mcause = 11
#No trap handler instruction may run before that entry: the handler's first instruction counts in x31
#The ROM then clears dcsr.step and the handler runs normally
#With no halt the ROM never runs, and the program must still pass

#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

#Debug CSRs, RISC-V Debug Spec v0.13.2
    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3

    .equ LOOP_COUNT,    10
    .equ CAUSE_ECALL_M, 11
    .equ DCSR_CAUSE_HALTREQ, 3
    .equ DCSR_CAUSE_STEP,    4
    .equ DCSR_STEP,     4

#Test program, M-mode
#mtvec in direct mode, medeleg stays 0 from reset so the ecall traps to M
    .section .text
    .globl _start
_start:
    li   x31, 0
    la   x5, trap_handler
    csrw mtvec, x5
#An unstepped ecall first, so the handler is already in the instruction cache
#A cache hit is the fastest the first handler instruction can reach issue
warm_ecall:
    ecall
#mepc and mcause are cleared so the values checked later can only come from the stepped ecall
    csrw mepc, x0
    csrw mcause, x0
    li   x10, 0
    li   x11, LOOP_COUNT
#Every loop instruction is stepped on the way to the ecall
count_loop:
    addi x10, x10, 1
    bne  x10, x11, count_loop
ecall_site:
    ecall
#The handler ran once per ecall and the loop ran to the end
after_ecall:
    li   x5, 2
    bne  x31, x5, fail
    bne  x10, x11, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop

fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

#M-mode trap handler, the only expected traps are the two ecalls
#Its first instruction is the marker the ROM checks was not run while stepping
    .balign 4
trap_handler:
    addi x31, x31, 1
    csrr x5, mcause
    li   x6, CAUSE_ECALL_M
    bne  x5, x6, fail
    csrr x5, mepc
    la   x6, warm_ecall
    beq  x5, x6, trap_return
    la   x6, ecall_site
    bne  x5, x6, fail
trap_return:
    addi x5, x5, 4
    csrw mepc, x5
    mret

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
    #Step entry: if the previous step ran the ecall, this is the entry under test
    la   x5, rom_ecall_stepped
    lw   x5, 0(x5)
    bnez x5, rom_after_ecall
    j    rom_check_dpc

#Halt request: start stepping
rom_halt_entry:
    csrsi CSR_DCSR, DCSR_STEP

#When dpc is the ecall, the next step runs it
rom_check_dpc:
    csrr x5, CSR_DPC
    la   x6, ecall_site
    bne  x5, x6, rom_resume
    la   x5, rom_ecall_stepped
    li   x6, 1
    sw   x6, 0(x5)
    j    rom_resume

#First entry after the stepped ecall, record what was seen for the waveform
rom_after_ecall:
    la   x5, rom_seen
    csrr x6, CSR_DPC
    sw   x6, 0(x5)
    csrr x6, mepc
    sw   x6, 4(x5)
    csrr x6, mcause
    sw   x6, 8(x5)
    csrr x6, CSR_DCSR
    sw   x6, 12(x5)
    sw   x31, 16(x5)
    #The halt must come before the handler: dpc = mtvec, and the marker ran only for warm_ecall
    csrr x5, CSR_DPC
    la   x6, trap_handler
    bne  x5, x6, rom_fail
    li   x6, 1
    bne  x31, x6, rom_fail
    #The ecall itself trapped normally to M
    csrr x5, mepc
    la   x6, ecall_site
    bne  x5, x6, rom_fail
    csrr x5, mcause
    li   x6, CAUSE_ECALL_M
    bne  x5, x6, rom_fail
    #dcsr.prv, bits 1:0, still M
    csrr x5, CSR_DCSR
    andi x5, x5, 0x3
    li   x6, 3
    bne  x5, x6, rom_fail
    #Stop stepping so the handler runs normally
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
rom_ecall_stepped:
    .word 0
#Seen on the entry after the ecall: dpc, mepc, mcause, dcsr, x31
rom_seen:
    .space 20
