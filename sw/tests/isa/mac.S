# Custom MAC instructions: reset value, lanes, signs, low-byte use by mac1,
# back-to-back sequences, mac.rd timing, persistence across other
# instructions, and accumulator wrap. Expected values computed by hand.
#include "test_macros.h"
TEST_START

    # Accumulator is 0 after reset
    li   t6, 1
    MAC_RD(a3)
    CHECK_REG(1, a3, 0)

    # mac1: -128 * -128
    li   t6, 2
    MAC_CLR
    li   a1, 0x80
    li   a2, 0x80
    MAC1(a1, a2)
    MAC_RD(a3)
    CHECK_REG(2, a3, 16384)

    # mac1 uses only bits 7:0 of each operand: 3 * -3
    li   t6, 3
    MAC_CLR
    li   a1, 0xdeadbe03
    li   a2, 0x123456fd
    MAC1(a1, a2)
    MAC_RD(a3)
    CHECK_REG(3, a3, 0xfffffff7)

    # mac4 lanes: 1*5 + 2*6 + 3*7 + 4*8 = 70
    li   t6, 4
    MAC_CLR
    li   a1, 0x01020304
    li   a2, 0x05060708
    MAC4(a1, a2)
    MAC_RD(a3)
    CHECK_REG(4, a3, 70)

    # mac4 mixed signs: -128*127 + 127*-128 + -1*1 + 1*-1 = -32514
    li   t6, 5
    MAC_CLR
    li   a1, 0x01ff7f80
    li   a2, 0xff01807f
    MAC4(a1, a2)
    MAC_RD(a3)
    CHECK_REG(5, a3, 0xffff80fe)

    # Back-to-back MAC instructions, mac.rd immediately after:
    # 2 * 65536 - 16256 + 70 = 114886
    li   t6, 6
    li   a1, 0x80808080
    li   a2, 0x7f
    li   a5, 0x80
    li   s1, 0x01020304
    li   s2, 0x05060708
    MAC_CLR
    MAC4(a1, a1)
    MAC4(a1, a1)
    MAC1(a2, a5)
    MAC4(s1, s2)
    MAC_RD(a3)
    CHECK_REG(6, a3, 114886)

    # mac.rd twice gives the same value; mac.rd does not change acc
    li   t6, 7
    MAC_RD(a3)
    MAC_RD(a4)
    bne  a3, a4, fail
    CHECK_REG(7, a4, 114886)

    # mac.rd x0 is discarded and leaves acc alone
    li   t6, 8
    MAC_RD(x0)
    add  a3, x0, x0
    CHECK_REG(8, a3, 0)
    MAC_RD(a3)
    CHECK_REG(9, a3, 114886)

    # Result usable by the very next instruction
    li   t6, 10
    MAC_RD(a3)
    addi a3, a3, 1
    CHECK_REG(10, a3, 114887)

    # Accumulator persists across loads, stores, branches and jumps
    li   t6, 11
    LA_ABS(s3, scratch)
    li   a1, 0x55
    sw   a1, 0(s3)
    lw   a2, 0(s3)
    beq  a1, a2, 1f
    j    fail
1:  jal  ra, 2f
2:  MAC_RD(a3)
    CHECK_REG(11, a3, 114886)

    # Same register as both operands; x0 as an operand contributes zero
    li   t6, 12
    MAC_CLR
    li   a1, 0x7f7f7f7f
    MAC4(a1, a1)
    MAC4(x0, a1)
    MAC1(a1, x0)
    MAC_RD(a3)
    CHECK_REG(12, a3, 64516)

    # mac.clr after accumulation
    li   t6, 13
    MAC_CLR
    MAC_RD(a3)
    CHECK_REG(13, a3, 0)

    # Wrap: 32768 x 65536 = 2^31 -> 0x80000000, one more -> 0x80010000
    li   t6, 14
    li   a1, 0x80808080
    li   a2, 32768
3:  MAC4(a1, a1)
    addi a2, a2, -1
    bnez a2, 3b
    MAC_RD(a3)
    CHECK_REG(14, a3, 0x80000000)
    MAC4(a1, a1)
    MAC_RD(a3)
    CHECK_REG(15, a3, 0x80010000)

    # Negative accumulation through zero
    li   t6, 16
    MAC_CLR
    li   a1, 0x01
    li   a2, 0xff
    MAC1(a1, a2)
    MAC_RD(a3)
    CHECK_REG(16, a3, 0xffffffff)

    # Cycle count: every MAC instruction takes 2 cycles. Counter samples
    # between two lw: LOADWB(1) + 3 MAC instructions (6) + FETCH(1) + EXEC(1) = 9
    li   t6, 17
    lw   a1, MMIO_CYCLE(s11)
    MAC_CLR
    MAC4(a1, a1)
    MAC_RD(a5)
    lw   a2, MMIO_CYCLE(s11)
    sub  a3, a2, a1
    CHECK_REG(17, a3, 9)

TEST_END

    .data
    .align 4
scratch: .word 0
