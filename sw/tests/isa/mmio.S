# MMIO: cycle counter, TX ready, putc, and exact CPI of the multi-cycle core.
#include "test_macros.h"
TEST_START

    # Two counter reads separated by one nop. Each lw samples the counter on
    # its EXEC edge. Between the two samples: LOADWB (1) + nop (2) +
    # FETCH of the second lw (1) + its EXEC (1) = 5 cycles.
    li   t6, 1
    lw   a1, MMIO_CYCLE(s11)
    nop
    lw   a2, MMIO_CYCLE(s11)
    sub  a3, a2, a1
    CHECK_REG(1, a3, 5)

    # Back-to-back reads: LOADWB (1) + FETCH (1) + EXEC (1) = 3
    li   t6, 2
    lw   a1, MMIO_CYCLE(s11)
    lw   a2, MMIO_CYCLE(s11)
    sub  a3, a2, a1
    CHECK_REG(2, a3, 3)

    # Counter keeps running (unsigned increase over a short loop)
    li   t6, 3
    lw   a1, MMIO_CYCLE(s11)
    li   a4, 10
1:  addi a4, a4, -1
    bnez a4, 1b
    lw   a2, MMIO_CYCLE(s11)
    bgeu a1, a2, fail

    # TX ready reads 1 in simulation
    li   t6, 4
    lw   a3, MMIO_TXRDY(s11)
    CHECK_REG(4, a3, 1)

    # putc (byte and word stores both print the low byte)
    li   a1, 'o'
    sb   a1, MMIO_PUTC(s11)
    li   a1, 'k'
    sw   a1, MMIO_PUTC(s11)

    # Reading RAM after an MMIO read returns RAM data again
    li   t6, 5
    LA_ABS(a5, val)
    lw   a3, MMIO_CYCLE(s11)
    lw   a3, 0(a5)
    CHECK_REG(5, a3, 0x600dcafe)

TEST_END

    .data
    .align 4
val: .word 0x600dcafe
