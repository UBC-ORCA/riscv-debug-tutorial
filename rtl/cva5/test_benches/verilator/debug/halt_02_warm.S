#DBG-HALT-02: halt with a div, mul and load outstanding, code already in the instruction cache
#The block runs twice, so on the second pass fetch keeps up and a halt can land behind the long operation
#PARAM is the delay of the halt request, which is raised just before the second pass
    .option norelax
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3
    .equ CTRL_BASE,     0x60000000
    .equ LOAD_MAGIC,    0x12345678

    .section .text
    .globl _start
_start:
    li   x20, CTRL_BASE
    lw   x21, 0x20(x20)
    li   x22, 0
    li   x23, 2
    li   x5, 1000000007
    li   x6, 13
    la   x24, load_data
    .balign 64
pass_start:
    addi x22, x22, 1
    li   x15, 0
    bne  x22, x23, block
    sw   x21, 0x10(x20)
block:
    div  x10, x5, x6
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    rem  x11, x5, x6
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    mul  x12, x5, x6
    addi x15, x15, 1
    addi x15, x15, 1
    mul  x13, x12, x6
    addi x15, x15, 1
    addi x15, x15, 1
#A new cache line each pass, so the load misses both times
    lw   x14, 0(x24)
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    addi x15, x15, 1
    addi x24, x24, 64
    bne  x22, x23, pass_start

#Wait for the halt, so every run has exactly one
    la   x16, rom_count
    li   x17, 1
    li   x18, 1000
wait_halt:
    addi x18, x18, -1
    beqz x18, fail
    lw   x19, 0(x16)
    bne  x19, x17, wait_halt
    li   x16, 76923077
    bne  x10, x16, fail
    li   x16, 6
    bne  x11, x16, fail
    li   x16, 115098203
    bne  x12, x16, fail
    li   x16, 1496276639
    bne  x13, x16, fail
    li   x16, LOAD_MAGIC + 1
    bne  x14, x16, fail
    li   x16, 18
    bne  x15, x16, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

    .org 0x1000
debug_rom_halt:
    j    halt_handler
    nop
debug_rom_exception:
    addi x0, x0, 0xF
    j    debug_rom_exception
halt_handler:
    csrw CSR_DSCRATCH0, x5
    csrw CSR_DSCRATCH1, x6
    la   x5, rom_count
    lw   x6, 0(x5)
    addi x6, x6, 1
    sw   x6, 0(x5)
    csrr x6, CSR_DSCRATCH1
    csrr x5, CSR_DSCRATCH0
    dret
    .balign 64
rom_count:
    .word 0
    .balign 64
load_data:
    .word LOAD_MAGIC
    .balign 64
    .word LOAD_MAGIC + 1
