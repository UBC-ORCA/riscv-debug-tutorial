//DBG-TRIG-05: a misaligned load faults while the breakpoint target waits for its result, the trap goes first
//The handler fixes the address and retries the load, so the target waits again and must then halt
#include "etp_common.inc"
    SETUP
    HALT
    la   x10, handler
    csrw mtvec, x10
    li   x15, 0
    la   x24, load_one + 1
    addi x12, x0, 1
    addi x13, x0, 1
    lw   x21, 0(x24)
target: add x20, x20, x21
    li   x31, 9
    li   x10, 1
    bne  x15, x10, fail
    li   x31, 10
    li   x10, 4
    bne  x14, x10, fail
    li   x31, 11
    li   x10, 1
    bne  x18, x10, fail
    bne  x20, x10, fail
    FINISH
//x18 is the number of debug entries seen when the trap was taken
handler:
    addi x15, x15, 1
    lw   x18, rom_count
    csrr x14, mcause
    la   x24, load_one
    mret
    FRAMEWORK
    .balign 64
load_one: .word 1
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
