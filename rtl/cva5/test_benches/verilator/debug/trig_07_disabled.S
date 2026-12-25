//DBG-TRIG-07: execute = 0 never halts, with the same target first hit while enabled
#include "etp_common.inc"
    SETUP
    li   x23, 2
    li   x21, 0x7fffffff
    li   x22, 0x7ffffffe
    HALT
loop:
    div  x24, x21, x22
target: add x20, x20, x24
    addi x23, x23, -1
    bnez x23, loop
    li   x31, 9
    li   x10, 2
    bne  x20, x10, fail
    FINISH
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, target
    SCRIPT 0, TRIG_OFF, target
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 0
expect_end:
traps:
traps_end:
