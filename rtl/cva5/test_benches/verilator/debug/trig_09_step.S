//DBG-TRIG-09: step the instruction before an illegal instruction that has a breakpoint
#include "etp_common.inc"
    SETUP
    HALT
before: addi x20, x20, 1
target: .word 0xffffffff
    li   x31, 9
    li   x10, 1
    bne  x20, x10, fail
    FINISH
    FRAMEWORK
script:
    SCRIPT STEP, TRIG_ON, target, before
    SCRIPT 0, dpc=target+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 1
expect_end:
traps:
traps_end:
