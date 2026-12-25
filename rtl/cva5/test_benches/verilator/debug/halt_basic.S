#Basic halt request test program
#The program runs from 0x80000000 and the debug ROM sits at HALT_ADDR = 0x80001000
#The ROM only runs dret, so the program must still reach the success instruction after a halt

#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

    .section .text
    .globl _start
_start:
    li   x1, 5
    li   x2, 7
    add  x3, x1, x2
    la   x4, value
    sw   x3, 0(x4)
    lw   x5, 0(x4)
    bne  x3, x5, fail
    li   x6, 12
    bne  x5, x6, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

    .balign 64
value:
    .word 0

#Debug ROM, HALT_ADDR and EXCEPTION_ADDR are 8 bytes apart
    .org 0x1000
debug_rom_halt:
    j    halt_handler
    nop
debug_rom_exception:
    j    exception_handler

halt_handler:
    dret

#No exception is expected in Debug Mode, so end the test as a failure
exception_handler:
    addi x0, x0, 0xF
exception_loop:
    j    exception_loop

    .balign 64
