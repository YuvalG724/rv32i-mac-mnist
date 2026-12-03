# jal and jalr: link values, offsets, bit-0 clearing, rd == rs1, calls.
#include "test_macros.h"
TEST_START

    # jal: jumps, and the link register holds the address of the next insn
    li   t6, 1
    jal  a3, j1
j1_ret:
    j    fail
j1:
    LA_ABS(a4, j1_ret)
    bne  a3, a4, fail

    # jalr with zero offset
    li   t6, 2
    LA_ABS(a1, j2)
    jalr a3, 0(a1)
j2_ret:
    j    fail
j2:
    LA_ABS(a4, j2_ret)
    bne  a3, a4, fail

    # jalr with positive offset
    li   t6, 3
    LA_ABS(a1, j3)
    addi a1, a1, -8
    jalr a3, 8(a1)
    j    fail
j3:

    # jalr with negative offset
    li   t6, 4
    LA_ABS(a1, j4)
    addi a1, a1, 16
    jalr a3, -16(a1)
    j    fail
j4:

    # jalr clears bit 0 of the target (target+1 is not a trap)
    li   t6, 5
    LA_ABS(a1, j5)
    addi a1, a1, 1
    jalr a3, 0(a1)
    j    fail
j5:

    # jalr with rd == rs1: target uses the old value
    li   t6, 6
    LA_ABS(a1, j6)
    jalr a1, 0(a1)
j6_ret:
    j    fail
j6:
    LA_ABS(a4, j6_ret)
    bne  a1, a4, fail

    # call / return
    li   t6, 7
    li   a3, 0
    jal  ra, func
    CHECK_REG(7, a3, 0x55)

    # long jal forward and backward
    li   t6, 8
    jal  zero, jfar_fwd
    j    fail
jfar_back:
    j    jfar_done
    .skip 3000
jfar_fwd:
    jal  zero, jfar_back
    j    fail
jfar_done:

    j    pass

func:
    li   a3, 0x55
    jalr zero, 0(ra)

TEST_END
