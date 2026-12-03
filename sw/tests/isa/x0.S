# Writes to x0 by every kind of instruction must be discarded.
#include "test_macros.h"
TEST_START

    LA_ABS(s1, word)
    li   a1, 0x11111111
    li   a2, 0x22222222

    addi  x0, zero, 5
    li t6, 1;  add a3, x0, x0; CHECK_REG(1, a3, 0)
    lui   x0, 0x12345
    li t6, 2;  add a3, x0, x0; CHECK_REG(2, a3, 0)
    auipc x0, 0x12345
    li t6, 3;  add a3, x0, x0; CHECK_REG(3, a3, 0)
    add   x0, a1, a2
    li t6, 4;  add a3, x0, x0; CHECK_REG(4, a3, 0)
    lw    x0, 0(s1)
    li t6, 5;  add a3, x0, x0; CHECK_REG(5, a3, 0)
    lb    x0, 0(s1)
    li t6, 6;  add a3, x0, x0; CHECK_REG(6, a3, 0)
    slli  x0, a1, 3
    li t6, 7;  add a3, x0, x0; CHECK_REG(7, a3, 0)
    jal   x0, 1f
1:  li t6, 8;  add a3, x0, x0; CHECK_REG(8, a3, 0)
    LA_ABS(a5, 2f)
    jalr  x0, 0(a5)
2:  li t6, 9;  add a3, x0, x0; CHECK_REG(9, a3, 0)

    # x0 as a source reads zero in every operand position
    li t6, 10; addi a3, x0, 7;   CHECK_REG(10, a3, 7)
    li t6, 11; sub  a3, x0, a1;  CHECK_REG(11, a3, 0xeeeeeeef)
    li t6, 12; sub  a3, a1, x0;  CHECK_REG(12, a3, 0x11111111)
    # storing x0 writes zero
    li   t6, 13
    sw   x0, 0(s1)
    lw   a3, 0(s1)
    CHECK_REG(13, a3, 0)

TEST_END

    .data
    .align 4
word: .word 0xdeadbeef
