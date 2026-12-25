//DBG-PRIO-03: the instruction after the stepped one has a breakpoint, the trigger wins
#include "etp_common.inc"
    SETUP
    HALT
before: addi x20, x20, 1
target: addi x20, x20, 16
    li   x31, 9
    li   x10, 17
    bne  x20, x10, fail
    FINISH
    FRAMEWORK
script:
    SCRIPT STEP, TRIG_ON, target, before
    SCRIPT 0, dpc=0
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 1
expect_end:
traps:
traps_end:
