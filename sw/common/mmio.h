/* Memory-mapped I/O of the SoC. */
#ifndef MMIO_H
#define MMIO_H

#include <stdint.h>

#define MMIO_PUTC   (*(volatile uint32_t *)0x10000000u)
#define MMIO_EXIT   (*(volatile uint32_t *)0x10000004u)
#define MMIO_CYCLE  (*(volatile uint32_t *)0x10000008u)
#define MMIO_TXRDY  (*(volatile uint32_t *)0x1000000Cu)

static inline uint32_t read_cycle(void) { return MMIO_CYCLE; }

static inline void putc_raw(char c)
{
    while (!MMIO_TXRDY) { }
    MMIO_PUTC = (uint8_t)c;
}

static inline __attribute__((noreturn)) void sys_exit(uint32_t code)
{
    MMIO_EXIT = code;
    for (;;) { }
}

#endif
