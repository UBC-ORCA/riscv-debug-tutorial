//DBG-TRIG-03: breakpoint on fence.i
#include "etp_common.inc"
    SETUP
    HALT
    la   x10, after
    csrw mepc, x10
    li   x10, 0x1800
    csrs mstatus, x10
    csrr x11, satp
target: .word 0x0000100f
after:
    FINISH
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, target
    SCRIPT
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target
expect_end:
traps:
traps_end:
