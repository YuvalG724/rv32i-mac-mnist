# Expected trap: mac.clr with funct7 = 1 (illegal custom-0 encoding).
# Passes only if the CPU halts with CAUSE_ILLEGAL at trap_here.
#include "test_macros.h"
TEST_START
EXPECT_TRAP(CAUSE_ILLEGAL)
    li   a0, 0x5a
    li   a1, 0x33
trap_here:
    .word 0x0200000b
    nop
    j    fail                   # reaching here means no trap: the exit code is non-zero

TEST_END
