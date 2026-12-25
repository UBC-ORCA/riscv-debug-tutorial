//DBG-EBRK-05, DBG-PRIO-03: step onto an ebreak with ebreakm set, ebreak wins
#include "etp_common.inc"
    SETUP
    HALT
em: ebreak
    addi x20, x20, 1
    FINISH
    FRAMEWORK
script:
    SCRIPT EBREAKM|STEP, dpc=em
    SCRIPT 0, dpc=em+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 1, PRV_M, em, 0
expect_end:
traps:
traps_end:
