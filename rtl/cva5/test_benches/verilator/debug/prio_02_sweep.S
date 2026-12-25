//DBG-PRIO-02: trigger, ebreak and step together, with debug_req rising PARAM cycles after the ROM writes it, the trigger wins
#include "etp_common.inc"
    SETUP
    HALT
target: ebreak
    addi x20, x20, 1
    FINISH
    FRAMEWORK
script:
    SCRIPT EBREAKM|STEP, TRIG_ON, target, target, REQ_PARAM
    SCRIPT 0, dpc=target+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 0
expect_end:
traps:
traps_end:
