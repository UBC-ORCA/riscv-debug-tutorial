//DBG-EBRK-05, DBG-PRIO-03: debug_req rises PARAM cycles after the ROM writes it, around an ebreak with ebreakm set
//Same cycle: one entry, cause 1. Request earlier: a halt with cause 3 first, then the ebreak still enters with cause 1
//The ebreak entry must never be lost, and a halt must never have dpc past the ebreak
#include "etp_common.inc"
    SETUP
    HALT
before:
    addi x20, x20, 1
    addi x20, x20, 1
    addi x20, x20, 1
    addi x20, x20, 1
em: ebreak
    addi x20, x20, 1
    la   x5, rom_count
    lw   x6, 0(x5)
    la   x5, rom_log + 32
    li   x7, 2
    beq  x6, x7, last_entry
    //A halt request entry came first
    li   x7, 3
    li   x31, 9
    bne  x6, x7, fail
    lw   x10, 0(x5)
    srli x10, x10, 6
    andi x10, x10, 7
    li   x31, 10
    bne  x10, x7, fail
    lw   x10, 4(x5)
    lw   x11, 8(x5)
    slli x11, x11, 2
    la   x12, before
    add  x11, x11, x12
    li   x31, 11
    bne  x10, x11, fail
    la   x11, em
    bgtu x10, x11, fail
    addi x5, x5, 32
last_entry:
    lw   x10, 0(x5)
    srli x10, x10, 6
    andi x10, x10, 7
    li   x7, 1
    li   x31, 12
    bne  x10, x7, fail
    lw   x10, 4(x5)
    la   x11, em
    li   x31, 13
    bne  x10, x11, fail
    lw   x10, 8(x5)
    li   x11, 4
    li   x31, 14
    bne  x10, x11, fail
    lw   x10, trap_count
    li   x31, 15
    bnez x10, fail
    j    pass
    FRAMEWORK
script:
    SCRIPT EBREAKM, dpc=before, req=REQ_PARAM
    SCRIPT EBREAKM
    SCRIPT EBREAKM
script_end:
expect:
expect_end:
traps:
traps_end:
