//DBG-PRIO-03: breakpoint on an ebreak with ebreakm set, the trigger wins
#include "etp_common.inc"
    SETUP
    HALT
target: ebreak
    addi x20, x20, 1
    FINISH
    FRAMEWORK
script:
    SCRIPT EBREAKM, TRIG_ON, target, target, 0
    SCRIPT 0, dpc=target+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 0
expect_end:
traps:
traps_end:
