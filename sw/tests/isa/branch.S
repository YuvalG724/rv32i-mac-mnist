# Conditional branches: taken / not taken, signed vs unsigned, backward
# loops, long forward and backward offsets.
#include "test_macros.h"
TEST_START

    # beq
    TEST_BR_TAKEN( 1, beq, 5, 5)
    TEST_BR_TAKEN( 2, beq, 0xffffffff, 0xffffffff)
    TEST_BR_NOT  ( 3, beq, 5, 6)
    TEST_BR_NOT  ( 4, beq, 0, 0x80000000)
    # bne
    TEST_BR_TAKEN( 5, bne, 5, 6)
    TEST_BR_TAKEN( 6, bne, 0x80000000, 0)
    TEST_BR_NOT  ( 7, bne, 7, 7)
    # blt (signed)
    TEST_BR_TAKEN( 8, blt, 0xffffffff, 0)
    TEST_BR_TAKEN( 9, blt, 0x80000000, 0x7fffffff)
    TEST_BR_TAKEN(10, blt, 0xfffffffe, 0xffffffff)
    TEST_BR_NOT  (11, blt, 0, 0xffffffff)
    TEST_BR_NOT  (12, blt, 5, 5)
    TEST_BR_NOT  (13, blt, 0x7fffffff, 0x80000000)
    # bge (signed)
    TEST_BR_TAKEN(14, bge, 0, 0xffffffff)
    TEST_BR_TAKEN(15, bge, 5, 5)
    TEST_BR_TAKEN(16, bge, 0x7fffffff, 0x80000000)
    TEST_BR_NOT  (17, bge, 0xffffffff, 0)
    TEST_BR_NOT  (18, bge, 0x80000000, 0x7fffffff)
    # bltu (unsigned): opposite of blt on the same operands
    TEST_BR_TAKEN(19, bltu, 0, 0xffffffff)
    TEST_BR_TAKEN(20, bltu, 0x7fffffff, 0x80000000)
    TEST_BR_NOT  (21, bltu, 0xffffffff, 0)
    TEST_BR_NOT  (22, bltu, 5, 5)
    TEST_BR_NOT  (23, bltu, 0x80000000, 0x7fffffff)
    # bgeu (unsigned)
    TEST_BR_TAKEN(24, bgeu, 0xffffffff, 0)
    TEST_BR_TAKEN(25, bgeu, 5, 5)
    TEST_BR_TAKEN(26, bgeu, 0x80000000, 0x7fffffff)
    TEST_BR_NOT  (27, bgeu, 0, 0xffffffff)
    TEST_BR_NOT  (28, bgeu, 0x7fffffff, 0x80000000)

    # Backward branch loop: count to 5
    li   t6, 29
    li   a1, 0
    li   a2, 5
loop1:
    addi a1, a1, 1
    bne  a1, a2, loop1
    CHECK_REG(29, a1, 5)

    # Backward signed loop from -3 up to 2
    li   t6, 30
    li   a1, -3
    li   a2, 2
    li   a3, 0
loop2:
    addi a3, a3, 1
    addi a1, a1, 1
    blt  a1, a2, loop2
    CHECK_REG(30, a3, 5)

    # Long forward and backward branch offsets (> 2 KiB, so imm[11] is used
    # and the backward offset is a large negative immediate). The skipped
    # region is zero-filled: executing it would trap as illegal.
    li   t6, 31
    beq  zero, zero, far_fwd
    j    fail
far_back:
    j    far_done
    .skip 3000
far_fwd:
    beq  zero, zero, far_back
    j    fail
far_done:

    # A not-taken branch with a misaligned target must not trap:
    # bne zero, zero, +6
    li   t6, 32
    .word 0x00001363
    nop

TEST_END
