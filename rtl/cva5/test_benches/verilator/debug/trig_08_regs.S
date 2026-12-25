//DBG-TRIG-08: trigger register access from Debug Mode, M, S and U
#include "etp_common.inc"
    SETUP
    .equ PATTERN, 0xdeadbeec
    HALT
    //Debug Mode writes, read back by the ROM, tselect was written with 5
    la   x5, rom_log
    lw   x10, 20(x5)
    li   x11, TRIG_ON
    li   x31, 9
    bne  x10, x11, fail
    lw   x10, 24(x5)
    li   x11, PATTERN
    li   x31, 10
    bne  x10, x11, fail
    lw   x10, 28(x5)
    li   x31, 11
    bnez x10, fail
    //M-mode writes are ignored and do not trap
    li   x10, 1
    csrw CSR_TSELECT, x10
    csrw CSR_TDATA1, x0
    csrw CSR_TDATA2, x0
    csrr x10, CSR_TSELECT
    li   x31, 12
    bnez x10, fail
    csrr x10, CSR_TDATA1
    li   x11, TRIG_ON
    li   x31, 13
    bne  x10, x11, fail
    csrr x10, CSR_TDATA2
    li   x11, PATTERN
    li   x31, 14
    bne  x10, x11, fail
    HALT
    la   x5, rom_log
    lw   x10, 52(x5)
    li   x11, TRIG_OFF
    li   x31, 15
    bne  x10, x11, fail
    ENTER PRV_S
s1: csrr x10, CSR_TSELECT
s2: csrr x10, CSR_TDATA1
s3: csrw CSR_TDATA2, x10
    TO_M
    ENTER PRV_U
u1: csrr x10, CSR_TSELECT
u2: csrr x10, CSR_TDATA1
u3: csrw CSR_TDATA2, x10
    TO_M
    FINISH
    FRAMEWORK
script:
    SCRIPT 0, TRIG_ON, PATTERN
    SCRIPT 0, 0, 0
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 3, PRV_M
expect_end:
traps:
    TRAP 2, s1
    TRAP 2, s2
    TRAP 2, s3
    TRAP 2, u1
    TRAP 2, u2
    TRAP 2, u3
traps_end:
