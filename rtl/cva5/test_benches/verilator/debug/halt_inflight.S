#DBG-HALT-02: precise halt with long-latency work in flight
#A div, a mul and a load that misses the data cache each run while younger instructions issue past them
#The testbench halts once, and run-halt-sweep moves that halt across every cycle of the program
#Each younger instruction adds 1 to x8, so one that is lost or run twice changes the final count
#The debug ROM only runs dret

#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR
    .option norelax

    .equ DIVIDEND,   1000000
    .equ DIVISOR,    7
    .equ QUOTIENT,   142857
    .equ MUL_A,      12345
    .equ MUL_B,      6789
    .equ PRODUCT,    83810205
    .equ LOAD_MAGIC, 0x5a5a1234
    .equ ADD_COUNT,  12

    .section .text
    .globl _start
_start:
    li   x8, 0
    li   x5, DIVIDEND
    li   x6, DIVISOR
    li   x7, MUL_A
    li   x9, MUL_B
    la   x28, load_value

#The divider takes many cycles, so the adds after it issue and finish first
    div  x10, x5, x6
    addi x8, x8, 1
    addi x8, x8, 1
    addi x8, x8, 1
    addi x8, x8, 1

    mul  x11, x7, x9
    addi x8, x8, 1
    addi x8, x8, 1
    addi x8, x8, 1
    addi x8, x8, 1

#Nothing has touched this cache line yet, so the load goes out to memory
    lw   x12, 0(x28)
    addi x8, x8, 1
    addi x8, x8, 1
    addi x8, x8, 1
    addi x8, x8, 1

#Every add ran exactly once, and every long-latency result arrived
    li   x29, ADD_COUNT
    bne  x8, x29, fail
    li   x29, QUOTIENT
    bne  x10, x29, fail
    li   x29, PRODUCT
    bne  x11, x29, fail
    li   x29, LOAD_MAGIC
    bne  x12, x29, fail
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop

    .balign 64
load_value:
    .word LOAD_MAGIC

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
