//DBG-TRIG-09: breakpoint on an ebreak with ebreakm clear, the trigger wins and no trap is taken
#include "etp_common.inc"
    SETUP
    HALT
    nop
    nop
target: ebreak
    FINISH
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, target
    SCRIPT 0, dpc=target+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target
expect_end:
traps:
traps_end:
