# lui and auipc, including immediates with bit 31 set.
#include "test_macros.h"
TEST_START

    li   t6, 1
    lui  a3, 0
    CHECK_REG(1, a3, 0x00000000)
    lui  a3, 0xfffff
    CHECK_REG(2, a3, 0xfffff000)
    lui  a3, 0x80000
    CHECK_REG(3, a3, 0x80000000)
    lui  a3, 0x7ffff
    CHECK_REG(4, a3, 0x7ffff000)
    lui  a3, 0x80000
    srai a3, a3, 12
    CHECK_REG(5, a3, 0xfff80000)

    # auipc a3, 0 gives the address of the auipc itself
    li   t6, 6
au0: auipc a3, 0
    LA_ABS(a4, au0)
    bne  a3, a4, fail

    li   t6, 7
au1: auipc a3, 1
    LA_ABS(a4, au1)
    li   a5, 0x1000
    add  a4, a4, a5
    bne  a3, a4, fail

    li   t6, 8
au2: auipc a3, 0x80000
    LA_ABS(a4, au2)
    li   a5, 0x80000000
    add  a4, a4, a5
    bne  a3, a4, fail

    li   t6, 9
au3: auipc a3, 0xfffff          # pc - 0x1000 (wraps)
    LA_ABS(a4, au3)
    li   a5, 0xfffff000
    add  a4, a4, a5
    bne  a3, a4, fail

TEST_END
