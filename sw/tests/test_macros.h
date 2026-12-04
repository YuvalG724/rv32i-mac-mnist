/* Self-checking directed test macros (assembly, preprocessed by GCC).
 *
 * s11 holds the MMIO base, t6 the current test number.
 * Pass: write 0 to the exit register.
 * Fail: write (test_number << 1) | 1 to the exit register (always non-zero,
 *       so a failure can never be mistaken for a pass).
 * Registers used by the macros: a1-a5, t6, s11.
 */
#define MMIO_BASE   0x10000000
#define MMIO_PUTC   0
#define MMIO_EXIT   4
#define MMIO_CYCLE  8
#define MMIO_TXRDY  12

/* Entry point plus a sanity check that bne is taken on unequal operands and
 * not taken on equal ones. All later checks rely on bne. */
#define TEST_START                                  \
    .section .text.init, "ax";                      \
    .globl _start;                                  \
_start:                                             \
    li   s11, MMIO_BASE;                            \
    li   t6, 1000;                                  \
    li   a1, 1;                                     \
    li   a2, 2;                                     \
    bne  a1, a2, 10001f;                            \
    j    fail;                                      \
10001:                                              \
    bne  a1, a1, fail;                              \
    bne  a1, a2, 10002f;                            \
    j    fail;                                      \
10002:

#define TEST_END                                    \
pass:                                               \
    sw   zero, MMIO_EXIT(s11);                      \
10003: j 10003b;                                    \
fail:                                               \
    slli t6, t6, 1;                                 \
    ori  t6, t6, 1;                                 \
    sw   t6, MMIO_EXIT(s11);                        \
10004: j 10004b;

/* Register-register op: rd = a3, sources a1/a2 must be preserved. */
#define TEST_RR(n, inst, exp, v1, v2)               \
    li   t6, n;                                     \
    li   a1, v1;                                    \
    li   a2, v2;                                    \
    inst a3, a1, a2;                                \
    li   a4, exp;                                   \
    bne  a3, a4, fail;                              \
    li   a5, v1;                                    \
    bne  a1, a5, fail;                              \
    li   a5, v2;                                    \
    bne  a2, a5, fail;

/* Register-immediate op: rd = a3, source a1 must be preserved. */
#define TEST_RI(n, inst, exp, v1, imm)              \
    li   t6, n;                                     \
    li   a1, v1;                                    \
    inst a3, a1, imm;                               \
    li   a4, exp;                                   \
    bne  a3, a4, fail;                              \
    li   a5, v1;                                    \
    bne  a1, a5, fail;

/* Destination equals first source. */
#define TEST_RR_SRC1_EQ_DEST(n, inst, exp, v1, v2)  \
    li   t6, n;                                     \
    li   a1, v1;                                    \
    li   a2, v2;                                    \
    inst a1, a1, a2;                                \
    li   a4, exp;                                   \
    bne  a1, a4, fail;

/* Destination equals second source. */
#define TEST_RR_SRC2_EQ_DEST(n, inst, exp, v1, v2)  \
    li   t6, n;                                     \
    li   a1, v1;                                    \
    li   a2, v2;                                    \
    inst a2, a1, a2;                                \
    li   a4, exp;                                   \
    bne  a2, a4, fail;

/* Compare a register with an expected constant. */
#define CHECK_REG(n, reg, exp)                      \
    li   t6, n;                                     \
    li   a4, exp;                                   \
    bne  reg, a4, fail;

/* Branch must be taken: the instruction after it must not execute. */
#define TEST_BR_TAKEN(n, inst, v1, v2)              \
    li   t6, n;                                     \
    li   a1, v1;                                    \
    li   a2, v2;                                    \
    inst a1, a2, 10010f;                            \
    j    fail;                                      \
10010:

/* Branch must not be taken. */
#define TEST_BR_NOT(n, inst, v1, v2)                \
    li   t6, n;                                     \
    li   a1, v1;                                    \
    li   a2, v2;                                    \
    inst a1, a2, fail;

/* Load absolute address of a label (code is linked at 0, non-PIC). */
#define LA_ABS(reg, sym)                            \
    lui  reg, %hi(sym);                             \
    addi reg, reg, %lo(sym);

/* Custom-0 MAC instructions (unused register fields are x0). */
#define MAC_CLR         .insn r 0x0B, 0, 0, x0, x0, x0
#define MAC4(a, b)      .insn r 0x0B, 1, 0, x0, a, b
#define MAC_RD(d)       .insn r 0x0B, 2, 0, d, x0, x0
#define MAC1(a, b)      .insn r 0x0B, 3, 0, x0, a, b

/* Expected-trap tests: define the expected cause as an absolute symbol. */
#define EXPECT_TRAP(cause)                          \
    .globl EXPECT_CAUSE;                            \
    .equ EXPECT_CAUSE, cause;

#define CAUSE_ILLEGAL   1
#define CAUSE_ECALL     2
#define CAUSE_EBREAK    3
#define CAUSE_MIS_LOAD  4
#define CAUSE_MIS_STORE 5
#define CAUSE_MIS_PC    6
