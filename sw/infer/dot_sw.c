/* Software dot product: plain C multiply. rv32i has no multiplier, so GCC
 * calls libgcc's __mulsi3 for every product. */
#include "nn.h"

int32_t __attribute__((noinline)) dot_s8(const int8_t *a, const int8_t *b, int n)
{
    int32_t acc = 0;
    for (int i = 0; i < n; i++)
        acc += (int32_t)a[i] * (int32_t)b[i];
    return acc;
}
