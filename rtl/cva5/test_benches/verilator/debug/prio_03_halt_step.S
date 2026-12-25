//DBG-PRIO-03, DBG-PRIO-05: debug_req rises PARAM cycles after the ROM writes it, around a single step
//Cause 3 or 4 with a matching dpc, exactly one entry, and no second halt after dret
//x26 is the cause and x27 is the number of instructions that ran before the entry
#include "etp_common.inc"
    SETUP
    HALT
step: addi x20, x20, 1
next: addi x20, x20, 1
    .rept 40
    nop
    .endr
    li   x31, 9
    li   x10, 2
    bne  x20, x10, fail
    la   x5, rom_log
    lw   x26, 32(x5)
    srli x26, x26, 6
    andi x26, x26, 7
    lw   x27, 40(x5)
    lw   x10, 36(x5)
    la   x11, step
    slli x12, x27, 2
    add  x11, x11, x12
    li   x31, 10
    bne  x10, x11, fail
    //A step entry must have run one instruction, a halt entry at most one
    li   x31, 11
    li   x10, 1
    bgtu x27, x10, fail
    li   x10, 3
    beq  x26, x10, cause_ok
    li   x10, 4
    bne  x26, x10, fail
    beqz x27, fail
cause_ok:
    la   x5, rom_count
    lw   x6, 0(x5)
    li   x31, 12
    li   x7, 2
    bne  x6, x7, fail
    la   x5, trap_count
    lw   x6, 0(x5)
    bnez x6, fail
    //Separate pass sites make the outcome visible in pc.log
    li   x10, 4
    beq  x26, x10, pass_step
    bnez x27, pass_halt_after
pass_halt_before:
    addi x0, x0, 0xA
1:  j    1b
pass_halt_after:
    addi x0, x0, 0xA
1:  j    1b
pass_step:
    addi x0, x0, 0xA
1:  j    1b
    FRAMEWORK
script:
    SCRIPT STEP, dpc=step, req=REQ_PARAM
    SCRIPT
script_end:
expect:
expect_end:
traps:
traps_end:
