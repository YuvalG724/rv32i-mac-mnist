# Register-immediate ALU instructions, including negative immediates.
#include "test_macros.h"
TEST_START

    # addi
    TEST_RI( 1, addi, 0x00000000, 0x00000000, 0)
    TEST_RI( 2, addi, 0x00000002, 0x00000001, 1)
    TEST_RI( 3, addi, 0xffffffff, 0x00000000, -1)
    TEST_RI( 4, addi, 0xfffff800, 0x00000000, -2048)
    TEST_RI( 5, addi, 0x000007ff, 0x00000000, 2047)
    TEST_RI( 6, addi, 0x7ffffffe, 0x7fffffff, -1)
    TEST_RI( 7, addi, 0x80000000, 0x7fffffff, 1)
    TEST_RI( 8, addi, 0x00000000, 0x00000800, -2048)
    # slti (signed)
    TEST_RI( 9, slti, 1, 0xffffffff, 0)
    TEST_RI(10, slti, 0, 0x00000000, -1)
    TEST_RI(11, slti, 1, 0x80000000, -2048)
    TEST_RI(12, slti, 0, 0x7fffffff, 2047)
    TEST_RI(13, slti, 0, 0xfffff800, -2048)
    # sltiu (immediate is sign-extended, then compared unsigned)
    TEST_RI(14, sltiu, 1, 0x00000000, -1)
    TEST_RI(15, sltiu, 0, 0xffffffff, -1)
    TEST_RI(16, sltiu, 1, 0x000007ff, -2048)
    TEST_RI(17, sltiu, 0, 0xfffff801, -2048)
    TEST_RI(18, sltiu, 1, 0x00000000, 1)
    # xori / ori / andi with negative and positive immediates
    TEST_RI(19, xori, 0xff00f0ff, 0x00ff0f00, -1)
    TEST_RI(20, xori, 0x00ff080f, 0x00ff0f00, 0x70f)
    TEST_RI(21, ori,  0xffffff0f, 0x00000f0f, -241)
    TEST_RI(22, ori,  0x123457ff, 0x12345678, 0x7ff)
    TEST_RI(23, andi, 0xff00ff00, 0xff00ff00, -241)
    TEST_RI(24, andi, 0x00000678, 0x12345678, 0x7ff)
    # slli / srli / srai: shift amounts 0, 1, 31
    TEST_RI(25, slli, 0x00000001, 0x00000001, 0)
    TEST_RI(26, slli, 0x00000002, 0x00000001, 1)
    TEST_RI(27, slli, 0x80000000, 0x00000001, 31)
    TEST_RI(28, slli, 0x23456780, 0x12345678, 4)
    TEST_RI(29, srli, 0x12345678, 0x12345678, 0)
    TEST_RI(30, srli, 0x7fffffff, 0xffffffff, 1)
    TEST_RI(31, srli, 0x00000001, 0x80000000, 31)
    TEST_RI(32, srai, 0x80000000, 0x80000000, 0)
    TEST_RI(33, srai, 0xc0000000, 0x80000000, 1)
    TEST_RI(34, srai, 0xffffffff, 0x80000000, 31)
    TEST_RI(35, srai, 0x00000000, 0x7fffffff, 31)
    TEST_RI(36, srai, 0xf8123456, 0x81234567, 4)
    # rd == rs1
    li   t6, 37
    li   a1, 100
    addi a1, a1, -101
    CHECK_REG(37, a1, 0xffffffff)
    # nop
    li   t6, 38
    li   a3, 0x5a5a5a5a
    nop
    CHECK_REG(38, a3, 0x5a5a5a5a)

TEST_END
