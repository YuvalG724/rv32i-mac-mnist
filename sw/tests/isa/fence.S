# fence and fence.i execute as no-ops: no trap, no register change, the
# following instructions run normally.
#include "test_macros.h"
TEST_START

    li   t6, 1
    li   a1, 0x13579bdf
    fence
    CHECK_REG(1, a1, 0x13579bdf)
    fence rw, rw
    CHECK_REG(2, a1, 0x13579bdf)
    fence iorw, iorw
    CHECK_REG(3, a1, 0x13579bdf)
    .word 0x0000100f            # fence.i (rv32i has no Zifencei mnemonic here)
    CHECK_REG(4, a1, 0x13579bdf)
    addi a1, a1, 1
    CHECK_REG(5, a1, 0x13579be0)

TEST_END
