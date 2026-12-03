/* Stack use: deep recursion, large local arrays, structs passed and
 * returned by value, stack-pointer alignment, recursive quicksort. */
#include "lib.h"

#define CHECK(id, cond) do { if (!(cond)) { fail_id = (id); goto fail; } } while (0)

struct big { uint32_t w[12]; uint8_t tag; };

static int __attribute__((noinline)) fib(int n)
{
    return n < 2 ? n : fib(n - 1) + fib(n - 2);
}

static uint32_t __attribute__((noinline)) ackermann(uint32_t m, uint32_t n)
{
    if (m == 0) return n + 1;
    if (n == 0) return ackermann(m - 1, 1);
    return ackermann(m - 1, ackermann(m, n - 1));
}

/* Recursion depth 500, every frame holds a local that is checked on unwind. */
static uint32_t __attribute__((noinline)) deep(uint32_t n)
{
    volatile uint32_t local = n ^ 0xa5a5a5a5u;
    if (n == 0) return 0;
    uint32_t s = deep(n - 1) + n;
    return ((local ^ 0xa5a5a5a5u) == n) ? s : 0xffffffffu;
}

static struct big __attribute__((noinline)) make_big(uint32_t seed)
{
    struct big b;
    for (int i = 0; i < 12; i++) b.w[i] = seed + (uint32_t)i;
    b.tag = (uint8_t)seed;
    return b;
}

static uint32_t __attribute__((noinline)) sum_big(struct big b)
{
    uint32_t s = b.tag;
    for (int i = 0; i < 12; i++) s += b.w[i];
    b.w[0] = 0;   /* modifies the callee's copy only */
    return s;
}

static void __attribute__((noinline)) quicksort(int32_t *a, int lo, int hi)
{
    if (lo >= hi) return;
    int32_t p = a[(lo + hi) / 2];
    int i = lo, j = hi;
    while (i <= j) {
        while (a[i] < p) i++;
        while (a[j] > p) j--;
        if (i <= j) { int32_t t = a[i]; a[i] = a[j]; a[j] = t; i++; j--; }
    }
    quicksort(a, lo, j);
    quicksort(a, i, hi);
}

static int __attribute__((noinline)) sp_aligned(void)
{
    volatile uint32_t x = 0;
    (void)x;
    return ((uintptr_t)__builtin_frame_address(0) & 15u) == 0;
}

int main(void)
{
    int fail_id = 0;

    CHECK(1, fib(20) == 6765);
    CHECK(2, ackermann(2, 3) == 9);
    CHECK(3, deep(500) == 125250u);
    CHECK(4, sp_aligned());

    struct big b = make_big(100);
    CHECK(5, sum_big(b) == 100u + 12u * 100u + 66u);   /* tag + sum(100..111) */
    CHECK(6, b.w[0] == 100u);                          /* caller's copy unchanged */

    /* 256-word local array */
    uint32_t arr[256];
    for (int i = 0; i < 256; i++) arr[i] = (uint32_t)i * 3u + 1u;
    uint32_t s = 0;
    for (int i = 0; i < 256; i++) s += arr[i];
    CHECK(7, s == 3u * 32640u + 256u);                 /* 3*sum(0..255) + 256 */

    int32_t v[64];
    uint32_t x = 12345u;
    int32_t sum_before = 0;
    for (int i = 0; i < 64; i++) {
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        v[i] = (int32_t)(x >> 8) - (1 << 23);           /* mixed signs */
        sum_before += v[i];
    }
    quicksort(v, 0, 63);
    int32_t sum_after = 0;
    for (int i = 0; i < 64; i++) {
        sum_after += v[i];
        if (i > 0) CHECK(8, v[i - 1] <= v[i]);
    }
    CHECK(9, sum_before == sum_after);

    print_str("stack ok\n");
    return 0;

fail:
    print_str("stack FAIL ");
    print_dec(fail_id);
    print_char('\n');
    return fail_id;
}
