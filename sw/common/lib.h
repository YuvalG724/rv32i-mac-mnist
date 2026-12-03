/* Tiny freestanding runtime: printing and the memory functions GCC may call. */
#ifndef LIB_H
#define LIB_H

#include <stddef.h>
#include <stdint.h>
#include "mmio.h"

void print_char(char c);
void print_str(const char *s);
void print_dec(int32_t v);
void print_udec(uint32_t v);
void print_hex(uint32_t v, int digits);   /* fixed width, lower case, no prefix */

void *memset(void *dst, int c, size_t n);
void *memcpy(void *dst, const void *src, size_t n);
int   memcmp(const void *a, const void *b, size_t n);

#endif
