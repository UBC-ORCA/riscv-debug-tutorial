#DBG-DMODE-01: debug CSRs outside Debug Mode are illegal in M, S and U
#The first halt proves the ROM can read and write all four, and fills them with known values
#Then every read and write is tried in M, S and U, 24 illegal instruction traps in all
#The second halt proves none of the illegal writes landed
#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3

    .equ DBG_REQ,       0x60000010
    .equ IRQ_SET,       0x60000014
    .equ IRQ_CLEAR,     0x60000018
    .equ PARAM,         0x60000020

#Request a halt after a delay, then wait until the debug ROM has run as entry number n
    .macro request_halt n
    li   x5, DBG_REQ
    li   x6, 60
    sw   x6, 0(x5)
    lw   x6, PARAM-DBG_REQ(x5)
    .endm
    .macro wait_halt n
    li   x18, 3000
    li   x19, \n
9:
    beq  x20, x19, 8f
    addi x18, x18, -1
    bnez x18, 9b
    j    fail
8:
    .endm

    .section .text
    .globl _start
_start:
    li   x20, 0

    .equ ROM_ENTRIES, 2
    .equ SENTINEL,    0x5A5A1234

    .macro try_csr csr
    li   x12, SENTINEL
    csrr x12, \csr
    li   x13, SENTINEL
    bne  x12, x13, fail
    csrw \csr, x13
    .endm
    .macro try_all
    try_csr CSR_DCSR
    try_csr CSR_DPC
    try_csr CSR_DSCRATCH0
    try_csr CSR_DSCRATCH1
    .endm
#Drop to the privilege in x8, continue at the label
    .macro enter_priv prv, target
    li   x5, 0x1800
    csrc mstatus, x5
    li   x8, \prv
    slli x5, x8, 11
    csrs mstatus, x5
    la   x5, \target
    csrw mepc, x5
    mret
    .endm

    la   x5, trap_handler
    csrw mtvec, x5
    li   x9, 0
    li   x8, 3
    request_halt
    wait_halt 1

    try_all
    li   x5, 8
    bne  x9, x5, fail

    la   x31, after_s
    enter_priv 1, s_code
s_code:
    try_all
    ecall
after_s:
    li   x5, 16
    bne  x9, x5, fail

    la   x31, after_u
    enter_priv 0, u_code
u_code:
    try_all
    ecall
after_u:
    li   x5, 24
    bne  x9, x5, fail

    request_halt
    wait_halt 2
    j    pass

#Counts illegal instruction traps from the expected privilege and skips the instruction
#An ecall from S or U returns to M at x31
    .balign 4
trap_handler:
    csrr x28, mstatus
    srli x28, x28, 11
    andi x28, x28, 3
    bne  x28, x8, fail
    csrr x28, mcause
    li   x29, 2
    beq  x28, x29, trap_illegal
    addi x29, x8, 8
    bne  x28, x29, fail
    jr   x31
trap_illegal:
    addi x9, x9, 1
    csrr x28, mepc
    addi x28, x28, 4
    csrw mepc, x28
    mret

pass:
    la   x5, rom_count
    lw   x5, 0(x5)
    li   x6, ROM_ENTRIES
    bne  x5, x6, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

#Debug ROM, HALT_ADDR and EXCEPTION_ADDR are 8 bytes apart
    .org 0x1000
debug_rom_halt:
    j    halt_handler
    nop
debug_rom_exception:

    j    rom_fail

halt_handler:
    bnez x20, rom_second
    li   x5, 0x11112222
    csrw CSR_DSCRATCH0, x5
    csrr x6, CSR_DSCRATCH0
    bne  x5, x6, rom_fail
    li   x5, 0x33334444
    csrw CSR_DSCRATCH1, x5
    csrr x6, CSR_DSCRATCH1
    bne  x5, x6, rom_fail
    csrr x5, CSR_DPC
    csrw CSR_DPC, x5
    #ebreaks set, so a stray write of the sentinel or of zero would show
    li   x5, 0x2000
    csrs CSR_DCSR, x5
    csrr x5, CSR_DCSR
    la   x6, rom_dcsr
    sw   x5, 0(x6)
    li   x7, 0x400020C3
    bne  x5, x7, rom_fail
    j    rom_done
rom_second:
    csrr x5, CSR_DSCRATCH0
    li   x6, 0x11112222
    bne  x5, x6, rom_fail
    csrr x5, CSR_DSCRATCH1
    li   x6, 0x33334444
    bne  x5, x6, rom_fail
    csrr x5, CSR_DCSR
    la   x6, rom_dcsr
    lw   x6, 0(x6)
    bne  x5, x6, rom_fail
#Count the entry in memory and hand the count to the program in x20
rom_done:
    la   x5, rom_count
    lw   x6, 0(x5)
    addi x6, x6, 1
    sw   x6, 0(x5)
    mv   x20, x6
    dret

rom_fail:
    addi x0, x0, 0xF
rom_fail_loop:
    j    rom_fail_loop

    .balign 64
rom_count:
    .word 0

rom_dcsr:
    .word 0
