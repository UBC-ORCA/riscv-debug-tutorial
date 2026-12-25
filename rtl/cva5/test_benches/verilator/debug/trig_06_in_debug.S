//DBG-TRIG-06: breakpoint on a debug ROM instruction that waits for a load never re-enters
#include "etp_common.inc"
    SETUP
    HALT
    HALT
    HALT
    FINISH
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, rom_stall
    SCRIPT 0, TRIG_ON, rom_stall
    SCRIPT
script_end:
expect:
    .rept 3
    EXPECT 3, PRV_M
    .endr
expect_end:
traps:
traps_end:
