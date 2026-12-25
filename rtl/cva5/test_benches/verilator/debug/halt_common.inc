#Shared by the halt_NN tests: debug ROM, PC table and checks
#Every instruction the program may legally be halted at is marked with AT v
#v is the value x20 must hold when dpc is that instruction, so dpc and the state it implies are checked together
    .option norelax
    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3
    .equ DBG_BASE,      0x60000010
    .equ REQ,   0
    .equ IRQ,   4
    .equ IRQCLR, 8
    .equ BOTH,  12
    .equ PARAM, 16
#Offsets in rom_data
    .equ R_COUNT,   0
    .equ R_DPC,     4
    .equ R_DCSR,    8
    .equ R_MEPC,    12
    .equ R_MCAUSE,  16
    .equ R_X20,     20

    .section .text
    .subsection 1
pc_table:
    .subsection 0

.macro AT v
.Lat\@:
    .pushsection .text, 1
    .word .Lat\@, \v
    .popsection
.endm

.macro PAD n, v
    .rept \n
    AT \v
    nop
    .endr
.endm

#Bounded wait until the ROM has run count times, x7 is rom_data
.macro WAIT_COUNT count, v
    AT \v
    li   x8, 2000
.Lwait\@:
    AT \v
    lw   x9, R_COUNT(x7)
    AT \v
    addi x9, x9, -\count
    AT \v
    beqz x9, .Ldone\@
    AT \v
    addi x8, x8, -1
    AT \v
    bnez x8, .Lwait\@
    AT \v
    j    fail
.Ldone\@:
.endm

#Check the last entry: count, cause 3, privilege, dpc in the table and x20 as expected there
.macro CHECK_ENTRY count, prv
    li   x24, \count
    li   x25, \prv
    jal  x31, check_entry
.endm
