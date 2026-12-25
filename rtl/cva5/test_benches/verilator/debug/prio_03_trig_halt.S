//DBG-PRIO-03: trigger and halt request, the trigger wins
#include "etp_common.inc"
    SETUP
    HALT
target: addi x20, x20, 16
    addi x20, x20, 1
    FINISH
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, target, target, PULSE_LONG
    SCRIPT 0, dpc=target+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 0
expect_end:
traps:
traps_end:
