/* Dot product with mac1: one byte load per operand and one mac1 per product. */
#include "mac.h"
#include "nn.h"

int32_t __attribute__((noinline)) dot_s8(const int8_t *a, const int8_t *b, int n)
{
    mac_clr();
    for (int i = 0; i < n; i++)
        mac1((uint32_t)a[i], (uint32_t)b[i]);
    return mac_rd();
}
