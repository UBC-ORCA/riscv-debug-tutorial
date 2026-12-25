//DBG-TRIG-05: as trig_05_dropped, but the target can issue at once after mret, so it needs the DBG-TRIG-01 fix
//The trap must be taken before any trigger entry, then the target must halt
#include "etp_common.inc"
    SETUP
    HALT
    la   x10, handler
    csrw mtvec, x10
    li   x15, 0
    li   x21, 0x7fffffff
    li   x22, 1
    la   x10, rom_count
    lw   x16, 1(x10)
target: add x20, x20, x21
    la   x10, trap_handler
    csrw mtvec, x10
    li   x31, 9
    li   x10, 1
    bne  x15, x10, fail
    li   x31, 10
    li   x10, 4
    bne  x14, x10, fail
    li   x31, 11
    li   x10, 1
    bne  x18, x10, fail
    FINISH
//x18 is the number of debug entries seen when the trap was taken
handler:
    addi x15, x15, 1
    la   x10, rom_count
    lw   x18, 0(x10)
    csrr x14, mcause
    csrr x10, mepc
    addi x10, x10, 4
    csrw mepc, x10
    .rept 6
    div  x21, x21, x22
    .endr
    mret
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, target
    SCRIPT
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 0
expect_end:
traps:
traps_end:
