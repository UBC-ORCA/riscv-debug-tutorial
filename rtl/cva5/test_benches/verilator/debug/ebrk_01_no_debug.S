//DBG-EBRK-01: ebreak with no enable set is a normal breakpoint trap in M, S and U
#include "etp_common.inc"
    SETUP
    HALT
em: ebreak
    ENTER PRV_S
es: ebreak
    TO_M
    ENTER PRV_U
eu: ebreak
    TO_M
    FINISH
    FRAMEWORK
script: SCRIPT
script_end:
expect: EXPECT 3, PRV_M
expect_end:
traps:
    TRAP 3, em
    TRAP 3, es
    TRAP 3, eu
traps_end:
