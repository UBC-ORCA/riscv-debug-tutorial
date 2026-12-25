//DBG-PRIO-03: breakpoint on an ebreak with ebreakm set, reached in normal flow, the trigger wins
#include "etp_common.inc"
    SETUP
    HALT
    nop
    nop
target: ebreak
    FINISH
    FRAMEWORK
script:
    SCRIPT EBREAKM, TRIG_ON, target
    SCRIPT 0, dpc=target+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target
expect_end:
traps:
traps_end:
