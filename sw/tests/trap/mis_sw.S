# Expected trap: sw at address 2 mod 4.
# Passes only if the CPU halts with this cause at trap_here.
#include "test_macros.h"
TEST_START
EXPECT_TRAP(CAUSE_MIS_STORE)
    LA_ABS(a1, data)
    li   a0, 0x5a
trap_here:
    sw a0, 2(a1)
    nop
    j    fail                   # reaching here means no trap: the exit code is non-zero

TEST_END

    .data
    .align 4
data: .word 0x11223344, 0x55667788