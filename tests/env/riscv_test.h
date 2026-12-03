// Minimal riscv-tests environment for this SoC: no CSRs, no traps, no
// privilege modes. Results are reported through the exit register at
// 0x10000004: 0 = pass, (TESTNUM << 1) | 1 = fail.
#ifndef _ENV_SOC_RISCV_TEST_H
#define _ENV_SOC_RISCV_TEST_H

#define RVTEST_RV32U .macro init; .endm
#define RVTEST_RV64U .macro init; .endm

#define TESTNUM gp

#define SOC_EXIT_ADDR 0x10000004

#define RVTEST_CODE_BEGIN                       \
        .section .text.init, "ax";              \
        .align 6;                               \
        .globl _start;                          \
_start:                                         \
        init;

// Reached only if a test falls off the end; traps as illegal.
#define RVTEST_CODE_END                         \
        .word 0x00000000;

#define RVTEST_PASS                             \
        fence;                                  \
        li a7, SOC_EXIT_ADDR;                   \
        sw zero, 0(a7);                         \
1:      j 1b;

// TESTNUM == 0 would mean "fail before any test ran": spin, which the
// testbench reports as a timeout (a failure). Otherwise exit non-zero.
#define RVTEST_FAIL                             \
        fence;                                  \
1:      beqz TESTNUM, 1b;                       \
        sll TESTNUM, TESTNUM, 1;                \
        or TESTNUM, TESTNUM, 1;                 \
        li a7, SOC_EXIT_ADDR;                   \
        sw TESTNUM, 0(a7);                      \
2:      j 2b;

#define EXTRA_DATA

#define RVTEST_DATA_BEGIN                       \
        EXTRA_DATA                              \
        .align 4;                               \
        .global begin_signature;                \
begin_signature:

#define RVTEST_DATA_END                         \
        .align 4;                               \
        .global end_signature;                  \
end_signature:

#endif
