#DBG-HALT-03: halt around mispredicted and correctly predicted branches
#PARAM below 256: predictor trained the wrong way, so every armed branch mispredicts
#PARAM from 256: predictor trained the right way
#Low 8 bits of PARAM are the debug_req delay
#include "halt_common.inc"
    .globl _start
_start:
    li   x5, DBG_BASE
    lw   x6, PARAM(x5)
    la   x7, rom_data
    li   x15, 6
#x21 = 0 is the armed direction, train with x21 = 1 to mispredict
    srli x16, x6, 8
    xori x16, x16, 1
    andi x6, x6, 0xFF
train:
    mv   x21, x16
    li   x18, 0
    j    body_entry
train_next:
    addi x15, x15, -1
    bnez x15, train
    li   x21, 0
    li   x18, 1
    j    body_entry

    .balign 64
body_entry:
    li   x20, 0
    beqz x18, body_pad
    sw   x6, REQ(x5)
body_pad:
    PAD  30, 0
    AT 0
    beq  x21, x0, b1
    addi x20, x20, 0x100
    addi x20, x20, 0x100
b1:
    AT 0
    addi x20, x20, 1
    AT 1
    addi x20, x20, 1
    AT 2
    beq  x21, x0, b2
    addi x20, x20, 0x100
    addi x20, x20, 0x100
b2:
    AT 2
    addi x20, x20, 1
    AT 3
    bne  x21, x0, b_wrong
    AT 3
    addi x20, x20, 1
b3:
    AT 4
    jal  x1, b_fn
    AT 5
    addi x20, x20, 1
    AT 6
    beqz x18, train_next
    WAIT_COUNT 1, 6
    li   x9, 6
    bne  x20, x9, fail
    CHECK_ENTRY 1, 3
    j    pass
b_wrong:
    addi x20, x20, 0x100
    j    b3
b_fn:
    AT 4
    addi x20, x20, 1
    AT 5
    jalr x0, 0(x1)
#include "halt_rom.inc"
