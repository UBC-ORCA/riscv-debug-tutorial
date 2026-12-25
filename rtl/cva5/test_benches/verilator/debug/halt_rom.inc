pass:
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

check_entry:
    la   x7, rom_data
    lw   x26, R_COUNT(x7)
    bne  x26, x24, fail
    lw   x26, R_DCSR(x7)
    andi x27, x26, 3
    bne  x27, x25, fail
    srli x27, x26, 6
    andi x27, x27, 7
    li   x28, 3
    bne  x27, x28, fail
    lw   x26, R_DPC(x7)
    lw   x29, R_X20(x7)
    la   x27, pc_table
check_next:
    lw   x28, 0(x27)
    beqz x28, fail
    beq  x28, x26, check_found
    addi x27, x27, 8
    j    check_next
check_found:
    lw   x28, 4(x27)
    bne  x28, x29, fail
    jalr x0, 0(x31)

    .org 0x1000
debug_rom_halt:
    j    halt_handler
    nop
debug_rom_exception:
    j    fail
halt_handler:
    csrw CSR_DSCRATCH0, x5
    csrw CSR_DSCRATCH1, x6
#ifdef ROM_EBREAKM
    li   x5, 0x8000
    csrs CSR_DCSR, x5
#endif
    la   x5, rom_data
    lw   x6, R_COUNT(x5)
    addi x6, x6, 1
    sw   x6, R_COUNT(x5)
    csrr x6, CSR_DPC
    sw   x6, R_DPC(x5)
    csrr x6, CSR_DCSR
    sw   x6, R_DCSR(x5)
    csrr x6, mepc
    sw   x6, R_MEPC(x5)
    csrr x6, mcause
    sw   x6, R_MCAUSE(x5)
    sw   x20, R_X20(x5)
#ifdef ROM_EBREAKM
    csrr x6, CSR_DCSR
    srli x6, x6, 6
    andi x6, x6, 7
    addi x6, x6, -1
    bnez x6, rom_not_ebreak
    csrr x6, CSR_DPC
    addi x6, x6, 4
    csrw CSR_DPC, x6
rom_not_ebreak:
#endif
    csrr x6, CSR_DSCRATCH1
    csrr x5, CSR_DSCRATCH0
    dret
    .balign 64
rom_data:
    .space 64
#Cold data for load misses, large enough for every store in the halt tests
    .balign 64
cold:
    .rept 256
    .word 7
    .endr
    .subsection 1
    .word 0, 0
    .subsection 0
