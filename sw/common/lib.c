#include "lib.h"

void print_char(char c) { putc_raw(c); }

void print_str(const char *s)
{
    while (*s)
        putc_raw(*s++);
}

void print_udec(uint32_t v)
{
    char buf[11];
    int i = 0;
    do {
        buf[i++] = (char)('0' + v % 10u);   /* libgcc __umodsi3 / __udivsi3 */
        v /= 10u;
    } while (v);
    while (i)
        putc_raw(buf[--i]);
}

void print_dec(int32_t v)
{
    if (v < 0) {
        putc_raw('-');
        print_udec(0u - (uint32_t)v);
    } else {
        print_udec((uint32_t)v);
    }
}

void print_hex(uint32_t v, int digits)
{
    for (int i = digits - 1; i >= 0; i--)
        putc_raw("0123456789abcdef"[(v >> (4 * i)) & 0xfu]);
}

/* GCC may emit calls to these even in freestanding code. The loops are
 * kept as loops (not turned back into calls to themselves) by -fno-builtin
 * on this file, set in the Makefile. */
void *memset(void *dst, int c, size_t n)
{
    unsigned char *d = dst;
    while (n--)
        *d++ = (unsigned char)c;
    return dst;
}

void *memcpy(void *dst, const void *src, size_t n)
{
    unsigned char *d = dst;
    const unsigned char *s = src;
    while (n--)
        *d++ = *s++;
    return dst;
}

int memcmp(const void *a, const void *b, size_t n)
{
    const unsigned char *x = a, *y = b;
    for (; n; n--, x++, y++)
        if (*x != *y)
            return *x - *y;
    return 0;
}
