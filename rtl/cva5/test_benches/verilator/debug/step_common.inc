#Shared by the DBG-STEP tests: a table-driven stepping debug ROM
#The program requests a halt, the ROM steps it to body, then steps the body one instruction at a time
#Each debug entry after that is compared with the next row of rom_table:
#dpc, dcsr.cause, mcause, mepc, mtval, dcsr.prv, hook, number of traps the handler has counted in x31
#A field of NOCHECK in the three trap CSRs is skipped
#The last row clears dcsr.step, so the program runs on and checks that every row was used
#PARAM bit 0 = 1 skips the warm-up pass, so the body is stepped with cold caches, the other bits delay the halt
#The ROM uses x5 to x9 and restores them

    .option norelax

    .equ CSR_DCSR,      0x7b0
    .equ CSR_DPC,       0x7b1
    .equ CSR_DSCRATCH0, 0x7b2
    .equ CSR_DSCRATCH1, 0x7b3
    .equ DCSR_STEP,     4
    .equ DCSR_EBREAKM,  0x8000
    .equ CAUSE_EBREAK,  1
    .equ CAUSE_HALTREQ, 3
    .equ CAUSE_STEP,    4
    .equ DBG_REQ,       0x60000010
    .equ IRQ_REQ,       0x60000014
    .equ IRQ_CLEAR,     0x60000018
    .equ PARAM,         0x60000020
    .equ NOCHECK,       0xAAAAAAAA
    .equ ROW_BYTES,     32

    .set TRAPS, 0
    .set PRV, 3

#The rows go after the program and the ROM
    .pushsection .text, 1
    .balign 32
rom_table:
    .popsection

    .macro ROW dpc, cause=CAUSE_STEP, mcause=NOCHECK, mepc=NOCHECK, mtval=NOCHECK, hook=0
    .pushsection .text, 1
    .word \dpc, \cause, \mcause, \mepc, \mtval, PRV, \hook, TRAPS
    .popsection
    .endm

#The next entry must be a step that stops right here
    .macro N hook=0
.Lrow\@:
    ROW  .Lrow\@, CAUSE_STEP, NOCHECK, NOCHECK, NOCHECK, \hook
    .endm

#The next entry must stop at the first handler instruction, then the 3 handler instructions are stepped
#mepc, mcause and mtval are written, and x31 shows the handler has not run yet
    .macro TRAP mcause, mepc, mtval
    .set TRAP_PRV, PRV
    .set PRV, 3
    ROW  handler, CAUSE_STEP, \mcause, \mepc, \mtval
    .set TRAPS, TRAPS + 1
    ROW  handler_1
    ROW  handler_2
    .set PRV, TRAP_PRV
    .endm

#Request a halt, then loop until the ROM has been entered
    .macro SYNC
    li   x5, PARAM
    lw   x6, 0(x5)
    srli x6, x6, 1
    andi x6, x6, 0xff
    li   x5, DBG_REQ
    sw   x6, 0(x5)
sync_loop:
    la   x5, rom_go
    lw   x6, 0(x5)
    beqz x6, sync_loop
    .endm

#x28 is 0 in the warm-up pass and 1 in the stepped pass
    .macro START
    li   x28, 0
    li   x5, PARAM
    lw   x6, 0(x5)
    andi x6, x6, 1
    beqz x6, body
stepped_pass:
    li   x28, 1
    li   x31, 0
    SYNC
    j    body
    .endm

#The last row stops at body_end
    .macro FINISH traps
    N
body_end:
    beqz x28, stepped_pass
    la   x5, rom_row
    lw   x5, 0(x5)
    la   x6, rom_table_end
    bne  x5, x6, fail
    li   x6, \traps
    bne  x31, x6, fail
    .endm

    .macro PASS_FAIL
    addi x0, x0, 0xA
pass_loop:
    j    pass_loop
fail:
    addi x0, x0, 0xF
fail_loop:
    j    fail_loop
    .endm

#Returns to the address the program left in x29
    .macro HANDLER
    .balign 4
handler:
    addi x31, x31, 1
handler_1:
    csrw mepc, x29
handler_2:
    mret
    .endm

    .macro DEBUG_ROM
    .org 0x1000
debug_rom_halt:
    j    halt_handler
    nop
debug_rom_exception:
    j    rom_fail

halt_handler:
    csrw CSR_DSCRATCH0, x5
    csrw CSR_DSCRATCH1, x6
    la   x5, rom_save
    sw   x7, 0(x5)
    sw   x8, 4(x5)
    sw   x9, 8(x5)
    csrr x7, CSR_DCSR
    srli x7, x7, 6
    andi x7, x7, 7
    la   x5, rom_go
    lw   x6, 0(x5)
    beqz x6, rom_first
    li   x8, 2
    beq  x6, x8, rom_check

#Stepping towards body
    li   x8, CAUSE_STEP
    bne  x7, x8, rom_fail
rom_sync:
    csrr x7, CSR_DPC
    la   x8, body
    bne  x7, x8, rom_resume
    li   x6, 2
    sw   x6, 0(x5)
    j    rom_resume

rom_first:
    li   x8, CAUSE_HALTREQ
    bne  x7, x8, rom_fail
    li   x6, 1
    sw   x6, 0(x5)
    jal  x9, rom_init
    csrsi CSR_DCSR, DCSR_STEP
    la   x5, rom_go
    j    rom_sync

#Compare this entry with its row
rom_check:
    la   x5, rom_row
    lw   x6, 0(x5)
    addi x8, x6, ROW_BYTES
    sw   x8, 0(x5)
    la   x5, rom_table_end
    bgeu x6, x5, rom_fail
    lw   x8, 4(x6)
    bne  x7, x8, rom_fail
    csrr x7, CSR_DPC
    lw   x8, 0(x6)
    bne  x7, x8, rom_fail
    csrr x7, CSR_DCSR
    andi x7, x7, 3
    lw   x8, 20(x6)
    bne  x7, x8, rom_fail
    lw   x8, 28(x6)
    bne  x31, x8, rom_fail
    li   x9, NOCHECK
    lw   x8, 8(x6)
    beq  x8, x9, rom_no_mcause
    csrr x7, mcause
    bne  x7, x8, rom_fail
rom_no_mcause:
    lw   x8, 12(x6)
    beq  x8, x9, rom_no_mepc
    csrr x7, mepc
    bne  x7, x8, rom_fail
rom_no_mepc:
    lw   x8, 16(x6)
    beq  x8, x9, rom_no_mtval
    csrr x7, mtval
    bne  x7, x8, rom_fail
rom_no_mtval:
    addi x7, x6, ROW_BYTES
    bne  x7, x5, rom_not_last
    csrci CSR_DCSR, DCSR_STEP
rom_not_last:
    lw   x8, 24(x6)
    beqz x8, rom_resume
    jalr x9, 0(x8)

rom_resume:
    la   x5, rom_save
    lw   x7, 0(x5)
    lw   x8, 4(x5)
    lw   x9, 8(x5)
    csrr x6, CSR_DSCRATCH1
    csrr x5, CSR_DSCRATCH0
    dret

rom_fail:
    addi x0, x0, 0xF
rom_fail_loop:
    j    rom_fail_loop

    .balign 64
#0 before the first entry, 1 while stepping to body, 2 while checking rows
rom_go:
    .word 0
rom_row:
    .word rom_table
rom_save:
    .space 12
    .pushsection .text, 1
rom_table_end:
    .popsection
    .endm
