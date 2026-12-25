#DBG-DMODE-05, 06 and 07: exceptions and ebreak inside Debug Mode
#PARAM = 0 halts from U-mode, PARAM = 1 from S-mode, with known values in the M and S trap CSRs
#Each exception must land on EXCEPTION_ADDR, and each ebreak on HALT_ADDR
#Neither may change a trap CSR, dpc or dcsr, and the hart must stay in Debug Mode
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

    .equ ROM_ENTRIES, 1
    .equ SENTINEL,    0x5A5A1234
    .equ EBREAKM,     0x8000
    .equ ROM_EXCEPTIONS, 9

    la   x5, trap_handler
    csrw mtvec, x5
    la   x5, fail
    csrw stvec, x5
    li   x5, 5
    csrw mcause, x5
    li   x5, 0x13579ACC
    csrw mtval, x5
    li   x5, 0x80000124
    csrw sepc, x5
    li   x5, 7
    csrw scause, x5
    li   x5, 0x2468ACE0
    csrw stval, x5
    li   x5, 0x1800
    csrc mstatus, x5
    li   x6, PARAM
    lw   x6, 0(x6)
    slli x6, x6, 11
    csrs mstatus, x6
    la   x5, u_code
    csrw mepc, x5
    mret
u_code:
    request_halt
    wait_halt 1
#Must trap, dret has to return to U or S
u_check:
    csrr x5, mstatus
    j    fail
    .balign 4
trap_handler:
    csrr x28, mcause
    li   x29, 2
    bne  x28, x29, fail
    csrr x28, mepc
    la   x29, u_check
    bne  x28, x29, fail
    li   x29, ROM_EXCEPTIONS
    bne  x24, x29, fail
    li   x29, 2
    bne  x25, x29, fail
    j    pass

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

    j    exception_handler

#Save or check every CSR an exception could have written, x5 to x7 are clobbered
    .macro each_csr op
    \op  mepc, 0
    \op  mcause, 4
    \op  mtval, 8
    \op  mstatus, 12
    \op  sepc, 16
    \op  scause, 20
    \op  stval, 24
    \op  CSR_DPC, 28
    .endm
    .macro save_csr csr, offset
    csrr x6, \csr
    sw   x6, \offset(x5)
    .endm
    .macro check_csr csr, offset
    csrr x6, \csr
    lw   x7, \offset(x5)
    bne  x6, x7, rom_fail
    .endm
#x22 is where the handler continues, x24 counts exceptions, x25 counts ebreaks
    .macro expect_exception insn:vararg
    la   x22, 7f
    li   x23, SENTINEL
    addi x26, x24, 1
    \insn
    j    rom_fail
7:
    bne  x24, x26, rom_fail
    li   x6, SENTINEL
    bne  x23, x6, rom_fail
    .endm

halt_handler:
    la   x5, rom_active
    lw   x6, 0(x5)
    bnez x6, ebreak_return
    li   x6, 1
    sw   x6, 0(x5)
    li   x24, 0
    li   x25, 0
    la   x5, rom_saved
    each_csr save_csr
    csrr x6, CSR_DCSR
    sw   x6, 32(x5)
    li   x7, 0x400000C0
    li   x8, PARAM
    lw   x8, 0(x8)
    or   x7, x7, x8
    bne  x6, x7, rom_fail

    la   x27, rom_word
    expect_exception .word 0xFFFFFFFF
    expect_exception ecall
    expect_exception lw x23, 1(x27)
    expect_exception sw x23, 2(x27)
    expect_exception lw x23, 0(x0)
    expect_exception sw x23, 0(x0)
    expect_exception csrr x23, 0x123
    expect_exception jr x0
    expect_exception jalr x0, 2(x27)
    lw   x6, 0(x27)
    bnez x6, rom_fail

#ebreak with ebreakm = 0, then with ebreakm = 1
    la   x22, first_ebreak_done
    ebreak
    j    rom_fail
first_ebreak_done:
    li   x6, EBREAKM
    csrs CSR_DCSR, x6
    la   x22, second_ebreak_done
    ebreak
    j    rom_fail
second_ebreak_done:
    csrr x5, CSR_DCSR
    li   x6, EBREAKM
    and  x5, x5, x6
    beqz x5, rom_fail
    csrc CSR_DCSR, x6
    li   x6, 2
    bne  x25, x6, rom_fail
    j    rom_done

exception_handler:
    addi x24, x24, 1
    j    check_all
ebreak_return:
    addi x25, x25, 1
#Reading dpc and dcsr also proves the hart is still in Debug Mode
check_all:
    la   x5, rom_saved
    each_csr check_csr
    csrr x6, CSR_DCSR
    li   x7, ~EBREAKM
    and  x6, x6, x7
    lw   x7, 32(x5)
    bne  x6, x7, rom_fail
    jr   x22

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

rom_active:
    .word 0
rom_word:
    .word 0
rom_saved:
    .space 36
