//DBG-TRIG-04: breakpoint on the wrong path of a mispredicted branch never halts
#include "etp_common.inc"
    SETUP
.macro WRONG_PATH target
    HALT
    j    7f
    .balign 64
7:  addi x14, x14, 1
    addi x15, x15, 1
    beq  x0, x0, 6f
\target:
    addi x20, x20, 1
    addi x20, x20, 1
    addi x20, x20, 1
    addi x20, x20, 1
6:
.endm
    WRONG_PATH w1
    WRONG_PATH w2
    WRONG_PATH w3
    WRONG_PATH w4
    HALT
    li   x31, 9
    bnez x20, fail
    FINISH
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, w1
    SCRIPT 0, TRIG_ON, w2
    SCRIPT 0, TRIG_ON, w3
    SCRIPT 0, TRIG_ON, w4
    SCRIPT
script_end:
expect:
    .rept 5
    EXPECT 3, PRV_M
    .endr
expect_end:
traps:
traps_end:
