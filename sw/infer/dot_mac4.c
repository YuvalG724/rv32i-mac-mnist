/* Dot product with mac4: one word load per operand brings in four int8
 * values, and one mac4 adds all four products. Requires 4-byte aligned
 * arrays and n % 4 == 0 (guaranteed by the exported model and images). */
#include "mac.h"
#include "nn.h"

/* may_alias: reading int8_t arrays through a 32-bit type is allowed */
typedef uint32_t __attribute__((may_alias, aligned(4))) word_t;

int32_t __attribute__((noinline)) dot_s8(const int8_t *a, const int8_t *b, int n)
{
    const word_t *pa = (const word_t *)a;
    const word_t *pb = (const word_t *)b;
    mac_clr();
    for (int i = 0; i < n / 4; i++)
        mac4(pa[i], pb[i]);
    return mac_rd();
}
