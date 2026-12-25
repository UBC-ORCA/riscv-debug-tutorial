//DBG-EBRK-02: ebreak with ebreakm set inside a trap handler enters Debug Mode and leaves mepc and mcause alone
#include "etp_common.inc"
    SETUP
    HALT
    la   x10, handler
    csrw mtvec, x10
bad: .word 0xffffffff
    la   x10, trap_handler
    csrw mtvec, x10
    li   x31, 9
    li   x10, 1
    bne  x20, x10, fail
    //The ROM logged mcause and mepc on the second entry
    la   x5, rom_log + 32
    lw   x10, 12(x5)
    li   x11, 2
    li   x31, 10
    bne  x10, x11, fail
    lw   x10, 16(x5)
    la   x11, bad
    li   x31, 11
    bne  x10, x11, fail
    FINISH
    .balign 4
handler:
    addi x20, x20, 1
eh: ebreak
    csrr x10, mepc
    addi x10, x10, 4
    csrw mepc, x10
    mret
    FRAMEWORK
script:
    SCRIPT EBREAKM
    SCRIPT 0, dpc=eh+4
script_end:
expect:
    EXPECT 3, PRV_M
    EXPECT 1, PRV_M, eh, 1
expect_end:
traps:
traps_end:
