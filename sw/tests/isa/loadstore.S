# Loads and stores: every width and lane, sign/zero extension, negative
# offsets, store merging, load-use and base-register overwrite.
#include "test_macros.h"
TEST_START

    LA_ABS(s1, d0)              # s1 = &d0, d1 = d0 + 4
    LA_ABS(s2, buf)             # s2 = &buf

    # d0 = 0x8a7b6c5d : bytes 5d 6c 7b 8a
    # d1 = 0x01f2e3d4 : bytes d4 e3 f2 01
    li t6, 1;  lb  a3, 0(s1); CHECK_REG( 1, a3, 0x0000005d)
    li t6, 2;  lb  a3, 1(s1); CHECK_REG( 2, a3, 0x0000006c)
    li t6, 3;  lb  a3, 2(s1); CHECK_REG( 3, a3, 0x0000007b)
    li t6, 4;  lb  a3, 3(s1); CHECK_REG( 4, a3, 0xffffff8a)
    li t6, 5;  lbu a3, 3(s1); CHECK_REG( 5, a3, 0x0000008a)
    li t6, 6;  lb  a3, 5(s1); CHECK_REG( 6, a3, 0xffffffe3)
    li t6, 7;  lbu a3, 5(s1); CHECK_REG( 7, a3, 0x000000e3)
    li t6, 8;  lbu a3, 4(s1); CHECK_REG( 8, a3, 0x000000d4)
    li t6, 9;  lb  a3, 7(s1); CHECK_REG( 9, a3, 0x00000001)
    li t6, 10; lh  a3, 0(s1); CHECK_REG(10, a3, 0x00006c5d)
    li t6, 11; lh  a3, 2(s1); CHECK_REG(11, a3, 0xffff8a7b)
    li t6, 12; lhu a3, 2(s1); CHECK_REG(12, a3, 0x00008a7b)
    li t6, 13; lh  a3, 4(s1); CHECK_REG(13, a3, 0xffffe3d4)
    li t6, 14; lhu a3, 4(s1); CHECK_REG(14, a3, 0x0000e3d4)
    li t6, 15; lh  a3, 6(s1); CHECK_REG(15, a3, 0x000001f2)
    li t6, 16; lw  a3, 0(s1); CHECK_REG(16, a3, 0x8a7b6c5d)
    li t6, 17; lw  a3, 4(s1); CHECK_REG(17, a3, 0x01f2e3d4)

    # Negative offsets
    addi s3, s1, 4              # s3 = &d1
    li t6, 18; lw  a3, -4(s3); CHECK_REG(18, a3, 0x8a7b6c5d)
    li t6, 19; lb  a3, -1(s3); CHECK_REG(19, a3, 0xffffff8a)
    li t6, 20; lhu a3, -2(s3); CHECK_REG(20, a3, 0x00008a7b)

    # sw / lw
    li   t6, 21
    li   a1, 0x12345678
    sw   a1, 0(s2)
    lw   a3, 0(s2)
    CHECK_REG(21, a3, 0x12345678)

    # sb into each lane of a zeroed word
    li   t6, 22
    sw   zero, 4(s2)
    li   a1, 0xaa
    sb   a1, 4(s2)
    lw   a3, 4(s2)
    CHECK_REG(22, a3, 0x000000aa)
    li   a1, 0xbb
    sb   a1, 5(s2)
    lw   a3, 4(s2)
    CHECK_REG(23, a3, 0x0000bbaa)
    li   a1, 0xcc
    sb   a1, 6(s2)
    lw   a3, 4(s2)
    CHECK_REG(24, a3, 0x00ccbbaa)
    li   a1, 0xdd
    sb   a1, 7(s2)
    lw   a3, 4(s2)
    CHECK_REG(25, a3, 0xddccbbaa)
    # sb stores only the low byte of rs2
    li   a1, 0x123456ef
    sb   a1, 4(s2)
    lw   a3, 4(s2)
    CHECK_REG(26, a3, 0xddccbbef)

    # sh into each half
    li   t6, 27
    sw   zero, 8(s2)
    li   a1, 0x1234
    sh   a1, 8(s2)
    lw   a3, 8(s2)
    CHECK_REG(27, a3, 0x00001234)
    li   a1, 0xdeadbeef         # only 0xbeef is stored
    sh   a1, 10(s2)
    lw   a3, 8(s2)
    CHECK_REG(28, a3, 0xbeef1234)
    li t6, 29; lh a3, 10(s2); CHECK_REG(29, a3, 0xffffbeef)

    # store with negative offset
    li   t6, 30
    addi s3, s2, 16
    li   a1, 0xcafef00d
    sw   a1, -4(s3)
    lw   a3, 12(s2)
    CHECK_REG(30, a3, 0xcafef00d)

    # store must not disturb neighbouring words
    li t6, 31; lw a3, 0(s2);  CHECK_REG(31, a3, 0x12345678)
    li t6, 32; lw a3, 4(s2);  CHECK_REG(32, a3, 0xddccbbef)
    li t6, 33; lw a3, 16(s2); CHECK_REG(33, a3, 0x00000000)

    # load-use: the loaded value is used by the very next instruction
    li   t6, 34
    lw   a3, 0(s1)
    addi a3, a3, 1
    CHECK_REG(34, a3, 0x8a7b6c5e)

    # load overwrites its own base register
    li   t6, 35
    LA_ABS(a1, d1)
    lw   a1, 0(a1)
    CHECK_REG(35, a1, 0x01f2e3d4)

    # back-to-back store then load of the same address
    li   t6, 36
    li   a1, 0x0badcafe
    sw   a1, 20(s2)
    lw   a3, 20(s2)
    CHECK_REG(36, a3, 0x0badcafe)

TEST_END

    .data
    .align 4
d0:  .word 0x8a7b6c5d
d1:  .word 0x01f2e3d4
buf: .space 32
