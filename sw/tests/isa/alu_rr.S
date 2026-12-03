# Register-register ALU instructions. Expected values computed by hand.
#include "test_macros.h"
TEST_START

    # add
    TEST_RR( 1, add, 0x00000000, 0x00000000, 0x00000000)
    TEST_RR( 2, add, 0x00000002, 0x00000001, 0x00000001)
    TEST_RR( 3, add, 0x00000000, 0xffffffff, 0x00000001)
    TEST_RR( 4, add, 0x80000000, 0x7fffffff, 0x00000001)
    TEST_RR( 5, add, 0xfffffffe, 0xffffffff, 0xffffffff)
    # sub
    TEST_RR( 6, sub, 0xffffffff, 0x00000000, 0x00000001)
    TEST_RR( 7, sub, 0x7fffffff, 0x80000000, 0x00000001)
    TEST_RR( 8, sub, 0x00000000, 0x12345678, 0x12345678)
    TEST_RR( 9, sub, 0x80000000, 0x00000000, 0x80000000)
    # sll: only rs2[4:0] is used
    TEST_RR(10, sll, 0x00000001, 0x00000001, 0)
    TEST_RR(11, sll, 0x00000002, 0x00000001, 1)
    TEST_RR(12, sll, 0x80000000, 0x00000001, 31)
    TEST_RR(13, sll, 0x00000001, 0x00000001, 32)
    TEST_RR(14, sll, 0x80000000, 0x00000001, 0xffffffff)
    TEST_RR(15, sll, 0x2468acf0, 0x12345678, 1)
    # slt (signed)
    TEST_RR(16, slt, 1, 0xffffffff, 0x00000000)
    TEST_RR(17, slt, 0, 0x00000000, 0xffffffff)
    TEST_RR(18, slt, 1, 0x80000000, 0x7fffffff)
    TEST_RR(19, slt, 0, 0x00000005, 0x00000005)
    # sltu (unsigned): same operands as slt give the opposite answers
    TEST_RR(20, sltu, 0, 0xffffffff, 0x00000000)
    TEST_RR(21, sltu, 1, 0x00000000, 0xffffffff)
    TEST_RR(22, sltu, 0, 0x80000000, 0x7fffffff)
    TEST_RR(23, sltu, 0, 0x00000005, 0x00000005)
    # xor
    TEST_RR(24, xor, 0xf0f0f0f0, 0xff00ff00, 0x0ff00ff0)
    TEST_RR(25, xor, 0x00000000, 0xffffffff, 0xffffffff)
    # srl
    TEST_RR(26, srl, 0x80000000, 0x80000000, 0)
    TEST_RR(27, srl, 0x40000000, 0x80000000, 1)
    TEST_RR(28, srl, 0x00000001, 0x80000000, 31)
    TEST_RR(29, srl, 0x40000000, 0x80000000, 0xffffffe1)
    # sra
    TEST_RR(30, sra, 0x80000000, 0x80000000, 0)
    TEST_RR(31, sra, 0xc0000000, 0x80000000, 1)
    TEST_RR(32, sra, 0xffffffff, 0x80000000, 31)
    TEST_RR(33, sra, 0x00000000, 0x7fffffff, 31)
    TEST_RR(34, sra, 0xf8123456, 0x81234567, 4)
    TEST_RR(35, sra, 0xc0000000, 0x80000000, 0xffffffe1)
    # or / and
    TEST_RR(36, or,  0xfff0fff0, 0xff00ff00, 0x0ff00ff0)
    TEST_RR(37, and, 0x0f000f00, 0xff00ff00, 0x0ff00ff0)
    # destination aliases a source
    TEST_RR_SRC1_EQ_DEST(38, add, 0x0000000c, 0x00000005, 0x00000007)
    TEST_RR_SRC2_EQ_DEST(39, sub, 0xfffffffe, 0x00000005, 0x00000007)
    TEST_RR_SRC1_EQ_DEST(40, sra, 0xffffffff, 0x80000000, 31)
    # same register for both sources
    li   t6, 41
    li   a1, 0x00000021
    add  a3, a1, a1
    CHECK_REG(41, a3, 0x00000042)

TEST_END
