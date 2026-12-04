# Without-MAC configuration only (HAS_MAC = 0): a valid mac.rd a0 must trap
# as illegal because the MAC unit is not present.
#include "test_macros.h"
TEST_START
EXPECT_TRAP(CAUSE_ILLEGAL)
    li   a0, 0x5a
    li   a1, 0x33
trap_here:
    MAC_RD(a0)
    nop
    j    fail

TEST_END
