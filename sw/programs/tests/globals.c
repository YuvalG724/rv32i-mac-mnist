/* Global and static data: .data initialisers, .bss cleared by crt0,
 * small data (gp-relative), .rodata tables, static locals, pointers in
 * initialised data, and byte/half-word struct members. */
#include "lib.h"

#define CHECK(id, cond) do { if (!(cond)) { fail_id = (id); goto fail; } } while (0)

int32_t  g_init = 0x12345678;                  /* small: .sdata */
int32_t  g_small_zero;                         /* small: .sbss  */
uint32_t g_table[8] = { 1, 2, 3, 5, 8, 13, 21, 34 };
uint32_t g_bss[200];                           /* .bss, must start zeroed */
char     g_str[] = "rv32i";
const uint16_t c_squares[10] = { 0, 1, 4, 9, 16, 25, 36, 49, 64, 81 };
uint32_t *g_ptr = &g_table[3];                 /* pointer in initialised data */

struct mixed { int8_t c; int16_t h; int32_t w; uint8_t uc; uint16_t uh; };
struct mixed g_mixed = { -5, -1234, -100000, 250, 60000 };

static uint32_t __attribute__((noinline)) counter(void)
{
    static uint32_t n;                          /* static local in .sbss */
    return ++n;
}

int main(void)
{
    int fail_id = 0;

    CHECK(1, g_init == 0x12345678);
    CHECK(2, g_small_zero == 0);
    for (int i = 0; i < 200; i++)
        CHECK(3, g_bss[i] == 0);
    CHECK(4, g_table[7] == 34u && g_table[0] == 1u);
    CHECK(5, g_str[0] == 'r' && g_str[4] == 'i' && g_str[5] == '\0');
    CHECK(6, *g_ptr == 5u);

    volatile int idx = 7;
    CHECK(7, c_squares[idx] == 49);

    CHECK(8, g_mixed.c == -5 && g_mixed.h == -1234 && g_mixed.w == -100000);
    CHECK(9, g_mixed.uc == 250 && g_mixed.uh == 60000);

    /* writes to globals of every width */
    g_mixed.c = 100; g_mixed.h = -32768; g_mixed.uc = 1; g_mixed.uh = 65535;
    CHECK(10, g_mixed.c == 100 && g_mixed.h == -32768 && g_mixed.uc == 1 && g_mixed.uh == 65535);
    CHECK(11, g_mixed.w == -100000);              /* neighbour untouched */

    g_init += 1;
    g_small_zero = -7;
    CHECK(12, g_init == 0x12345679 && g_small_zero == -7);

    for (int i = 0; i < 200; i++) g_bss[i] = (uint32_t)i;
    uint32_t s = 0;
    for (int i = 0; i < 200; i++) s += g_bss[i];
    CHECK(13, s == 19900u);

    g_str[0] = 'R';
    CHECK(14, g_str[0] == 'R' && g_str[1] == 'v');

    for (int i = 0; i < 4; i++) counter();
    CHECK(15, counter() == 5u);

    print_str("globals ok\n");
    return 0;

fail:
    print_str("globals FAIL ");
    print_dec(fail_id);
    print_char('\n');
    return fail_id;
}
