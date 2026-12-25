//DBG-PRIO-06: debug_req, an interrupt and a breakpoint together on an illegal instruction, the trigger wins
#include "etp_common.inc"
    SETUP
    li   x10, 0x800
    csrs mie, x10
    csrsi mstatus, 8
    la   x22, load_one
    li   x23, 7
    HALT
target: .word 0xffffffff
after:
    addi x20, x20, 1
    csrci mstatus, 8
    li   x31, 9
    li   x10, 1
    bne  x20, x10, fail
    FINISH
    FRAMEWORK
load_one: .word 1
script:
    SCRIPT 0, TRIG_ON, target, target, PULSE_LONG, BOTH_REQ
    SCRIPT 0, dpc=target+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 2, PRV_M, target, 0
expect_end:
traps:
traps_end:
