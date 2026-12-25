//DBG-EBRK-02: ebreak with only the matching enable set enters Debug Mode from M, S and U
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
script:
    SCRIPT EBREAKM
    SCRIPT EBREAKS, dpc=em+4
    SCRIPT EBREAKU, dpc=es+4
    SCRIPT 0, dpc=eu+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 1, PRV_M, em
    EXPECT 1, PRV_S, es
    EXPECT 1, PRV_U, eu
expect_end:
traps:
traps_end:
