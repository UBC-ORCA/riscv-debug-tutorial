//DBG-TRIG-02: breakpoint on an instruction waiting for a divide, then for a load
#include "etp_common.inc"
    SETUP
    HALT
    li   x21, 0x7fffffff
    li   x22, 0x7ffffffe
    div  x21, x21, x22
t1: add  x20, x20, x21
    la   x22, load_one
    lw   x21, 0(x22)
t2: add  x20, x20, x21
    li   x21, 2
    li   x31, 9
    bne  x20, x21, fail
    FINISH
    FRAMEWORK
load_one: .word 1
script:
    SCRIPT 0, TRIG_ON, t1
    SCRIPT 0, TRIG_ON, t2
    SCRIPT
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, t1, 0
    EXPECT 2, PRV_M, t2, 1
expect_end:
traps:
traps_end:
