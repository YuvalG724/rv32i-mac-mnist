/* Software multiply / divide through libgcc (rv32i has no M extension).
 * Directed cases with constants from swmul_ref.py, plus 1000 random
 * cases cross-checked against shift-add / restoring-division routines
 * written here, and a checksum that must equal the Python reference. */
#include "lib.h"

#define CHECK(id, cond) do { if (!(cond)) { fail_id = (id); goto fail; } } while (0)

/* volatile operands stop GCC from folding the libgcc calls away */
static volatile int32_t  vs[2];
static volatile uint32_t vu[2];

static uint32_t mul_u32(uint32_t a, uint32_t b) { vu[0] = a; vu[1] = b; return vu[0] * vu[1]; }
static int32_t  div_s32(int32_t a, int32_t b)   { vs[0] = a; vs[1] = b; return vs[0] / vs[1]; }
static int32_t  mod_s32(int32_t a, int32_t b)   { vs[0] = a; vs[1] = b; return vs[0] % vs[1]; }
static uint32_t div_u32(uint32_t a, uint32_t b) { vu[0] = a; vu[1] = b; return vu[0] / vu[1]; }
static uint32_t mod_u32(uint32_t a, uint32_t b) { vu[0] = a; vu[1] = b; return vu[0] % vu[1]; }
static uint64_t mul_u64(uint32_t a, uint32_t b) { vu[0] = a; vu[1] = b; return (uint64_t)vu[0] * vu[1]; }
static int64_t  mul_s64(int32_t a, int32_t b)   { vs[0] = a; vs[1] = b; return (int64_t)vs[0] * vs[1]; }

/* Independent references: no multiply or divide operators. */
static uint32_t ref_mul(uint32_t a, uint32_t b)
{
    uint32_t r = 0;
    while (b) {
        if (b & 1u) r += a;
        a <<= 1;
        b >>= 1;
    }
    return r;
}

static uint64_t ref_mul64(uint64_t a, uint64_t b)
{
    uint64_t r = 0;
    while (b) {
        if (b & 1u) r += a;
        a <<= 1;
        b >>= 1;
    }
    return r;
}

static void ref_divu(uint32_t n, uint32_t d, uint32_t *q, uint32_t *r)
{
    uint32_t quo = 0, rem = 0;
    for (int i = 31; i >= 0; i--) {
        rem = (rem << 1) | ((n >> i) & 1u);
        if (rem >= d) { rem -= d; quo |= 1u << i; }
    }
    *q = quo; *r = rem;
}

static uint32_t xorshift(uint32_t *s)
{
    uint32_t x = *s;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    *s = x;
    return x;
}

static uint32_t rotl(uint32_t x, int n) { return (x << n) | (x >> (32 - n)); }

int main(void)
{
    int fail_id = 0;

    /* 32-bit multiply (low word) */
    CHECK(1,  mul_u32(0, 0) == 0x00000000u);
    CHECK(2,  mul_u32(1, (uint32_t)-1) == 0xffffffffu);
    CHECK(3,  mul_u32((uint32_t)-1, (uint32_t)-1) == 0x00000001u);
    CHECK(4,  mul_u32(12345, 6789) == 0x04fed79du);
    CHECK(5,  mul_u32((uint32_t)-12345, 6789) == 0xfb012863u);
    CHECK(6,  mul_u32(46341, 46341) == 0x80001219u);
    CHECK(7,  mul_u32(0x7fffffffu, 2) == 0xfffffffeu);
    CHECK(8,  mul_u32(0x80000000u, (uint32_t)-1) == 0x80000000u);
    CHECK(9,  mul_u32(0x12345678u, 0x9abcdef0u) == 0x242d2080u);
    CHECK(10, mul_u32((uint32_t)-128, (uint32_t)-128) == 0x00004000u);
    CHECK(11, mul_u32(65535, 65537) == 0xffffffffu);
    CHECK(12, mul_u32(0xdeadbeefu, 0xcafebabeu) == 0x88cf5b62u);

    /* 64-bit products */
    CHECK(13, mul_u64(0xffffffffu, 0xffffffffu) == 0xfffffffe00000001ull);
    CHECK(14, mul_u64(0x12345678u, 0x9abcdef0u) == 0x0b00ea4e242d2080ull);
    CHECK(15, mul_s64(-12345, 678901) == -8381032845ll);
    CHECK(16, mul_s64(INT32_MIN, INT32_MIN) == 4611686018427387904ll);

    /* signed division truncates toward zero; remainder takes the dividend's sign */
    CHECK(17, div_s32(100, 7) == 14   && mod_s32(100, 7) == 2);
    CHECK(18, div_s32(-100, 7) == -14 && mod_s32(-100, 7) == -2);
    CHECK(19, div_s32(100, -7) == -14 && mod_s32(100, -7) == 2);
    CHECK(20, div_s32(-100, -7) == 14 && mod_s32(-100, -7) == -2);
    CHECK(21, div_s32(INT32_MAX, 3) == 715827882 && mod_s32(INT32_MAX, 3) == 1);
    CHECK(22, div_s32(INT32_MIN, 2) == -1073741824 && mod_s32(INT32_MIN, 2) == 0);
    CHECK(23, div_s32(INT32_MIN, 3) == -715827882 && mod_s32(INT32_MIN, 3) == -2);

    /* unsigned division */
    CHECK(24, div_u32(0xffffffffu, 3) == 1431655765u && mod_u32(0xffffffffu, 3) == 0);
    CHECK(25, div_u32(0x80000000u, 7) == 306783378u  && mod_u32(0x80000000u, 7) == 2);
    CHECK(26, div_u32(12345678u, 1000) == 12345u     && mod_u32(12345678u, 1000) == 678u);

    /* random cases */
    uint32_t st = 0x2545F491u, acc = 0;
    for (int i = 0; i < 1000; i++) {
        uint32_t a = xorshift(&st);
        uint32_t b = xorshift(&st);
        int32_t sa = (int32_t)a;
        int32_t sb = (int32_t)(b >> (i % 31));
        if (sb == 0) sb = 1;
        if (sa == INT32_MIN && sb == -1) sb = 1;
        uint32_t ub = b >> (i % 29);
        if (ub == 0) ub = 1;

        uint32_t p  = mul_u32(a, b);
        int32_t  q  = div_s32(sa, sb);
        int32_t  r  = mod_s32(sa, sb);
        uint32_t uq = div_u32(a, ub);
        uint32_t ur = mod_u32(a, ub);
        int64_t  p64 = mul_s64(sa, (int32_t)b);

        CHECK(100, p == ref_mul(a, b));
        CHECK(101, (uint32_t)q * (uint32_t)sb + (uint32_t)r == (uint32_t)sa);   /* identity, wrapping */
        CHECK(102, r == 0 || ((r < 0) == (sa < 0)));
        uint32_t rq, rr;
        ref_divu(a, ub, &rq, &rr);
        CHECK(103, uq == rq && ur == rr);
        CHECK(104, (uint64_t)p64 == ref_mul64((uint64_t)(int64_t)sa, (uint64_t)(int64_t)(int32_t)b));

        acc = rotl(acc, 5) ^ p ^ (uint32_t)q ^ ((uint32_t)r << 1) ^ uq ^ ur ^
              (uint32_t)p64 ^ (uint32_t)((uint64_t)p64 >> 32);
    }
    CHECK(200, acc == 0x0ef0547au);

    print_str("swmul ok\n");
    return 0;

fail:
    print_str("swmul FAIL ");
    print_dec(fail_id);
    print_char('\n');
    return fail_id;
}
