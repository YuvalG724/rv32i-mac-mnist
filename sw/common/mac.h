/* Inline wrappers for the custom-0 MAC instructions.
 * All are `asm volatile`, so GCC keeps them in program order relative to
 * each other (the accumulator is state GCC cannot see). Unused register
 * fields are x0, as the hardware requires. */
#ifndef MAC_H
#define MAC_H

#include <stdint.h>

/* acc = 0 */
static inline void mac_clr(void)
{
    __asm__ volatile(".insn r 0x0B, 0, 0, x0, x0, x0");
}

/* acc += sum of the four signed byte-lane products of a and b */
static inline void mac4(uint32_t a, uint32_t b)
{
    __asm__ volatile(".insn r 0x0B, 1, 0, x0, %0, %1" : : "r"(a), "r"(b));
}

/* return acc */
static inline int32_t mac_rd(void)
{
    int32_t r;
    __asm__ volatile(".insn r 0x0B, 2, 0, %0, x0, x0" : "=r"(r));
    return r;
}

/* acc += (int8_t)a * (int8_t)b  (only bits 7:0 of each operand are used) */
static inline void mac1(uint32_t a, uint32_t b)
{
    __asm__ volatile(".insn r 0x0B, 3, 0, x0, %0, %1" : : "r"(a), "r"(b));
}

#endif
