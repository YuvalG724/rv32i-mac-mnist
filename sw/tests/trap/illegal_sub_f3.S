# Expected trap: OP with funct7 = 0100000 and funct3 = 001 (no "subl").
# Passes only if the CPU halts with this cause at trap_here.
#include "test_macros.h"
TEST_START
EXPECT_TRAP(CAUSE_ILLEGAL)

    li   a0, 0x5a
trap_here:
    .word 0x40001033
    nop
    j    fail                   # reaching here means no trap: the exit code is non-zero

TEST_END

    .data
    .align 4
data: .word 0x11223344, 0x55667788