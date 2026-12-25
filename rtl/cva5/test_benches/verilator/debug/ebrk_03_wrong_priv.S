//DBG-EBRK-03: ebreak with only the other two enables set is a normal trap in M, S and U
#include "etp_common.inc"
    SETUP
    HALT
em: ebreak
    HALT
    ENTER PRV_S
es: ebreak
    TO_M
    HALT
    ENTER PRV_U
eu: ebreak
    TO_M
    FINISH
    FRAMEWORK
script:
    SCRIPT EBREAKS|EBREAKU
    SCRIPT EBREAKM|EBREAKU
    SCRIPT EBREAKM|EBREAKS
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 3, PRV_M
    EXPECT 3, PRV_M
expect_end:
traps:
    TRAP 3, em
    TRAP 3, es
    TRAP 3, eu
traps_end:
