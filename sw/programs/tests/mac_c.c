/* C-level test of the MAC inline wrappers (sw/common/mac.h): ordering of
 * volatile asm, agreement with a plain C reference on random and corner
 * vectors, mac1/mac4 mixing, and accumulator wrap. */
#include "lib.h"
#include "mac.h"

#define CHECK(id, cond) do { if (!(cond)) { fail_id = (id); goto fail; } } while (0)
#define N 196

typedef uint32_t __attribute__((may_alias, aligned(4))) word_t;

static int8_t va[N] __attribute__((aligned(4)));
static int8_t vb[N] __attribute__((aligned(4)));

static uint32_t xs = 0x9e3779b9u;
static uint32_t rnd(void) { xs ^= xs << 13; xs ^= xs >> 17; xs ^= xs << 5; return xs; }

static int8_t rnd_s8(void)
{
    static const int8_t corners[] = {-128, 127, -1, 0, 1, -127};
    uint32_t r = rnd();
    return (r & 7) < 2 ? corners[(r >> 3) % 6] : (int8_t)(r >> 8);
}

static int32_t ref_dot(int n)
{
    int32_t s = 0;
    for (int i = 0; i < n; i++)
        s += (int32_t)va[i] * (int32_t)vb[i];   /* libgcc __mulsi3 */
    return s;
}

int main(void)
{
    int fail_id = 0;

    /* ordering: two reads around an accumulate must differ correctly */
    mac_clr();
    mac4(0x01020304u, 0x01010101u);      /* 10 */
    int32_t r1 = mac_rd();
    mac4(0x01020304u, 0x01010101u);
    int32_t r2 = mac_rd();
    mac_clr();
    int32_t r3 = mac_rd();
    CHECK(1, r1 == 10 && r2 == 20 && r3 == 0);

    /* mac1 uses the low byte only, signed */
    mac_clr();
    mac1(0xffffff80u, 0x12345680u);      /* -128 * -128 */
    mac1(0x0000007fu, 0xffffff80u);      /* 127 * -128 */
    CHECK(2, mac_rd() == 16384 - 16256);

    /* random vectors: mac1 loop, mac4 loop, and a mix all equal the C reference */
    for (int t = 0; t < 40; t++) {
        for (int i = 0; i < N; i++) { va[i] = rnd_s8(); vb[i] = rnd_s8(); }
        int32_t ref = ref_dot(N);

        mac_clr();
        for (int i = 0; i < N; i++) mac1((uint32_t)va[i], (uint32_t)vb[i]);
        CHECK(10, mac_rd() == ref);

        const word_t *pa = (const word_t *)va, *pb = (const word_t *)vb;
        mac_clr();
        for (int i = 0; i < N / 4; i++) mac4(pa[i], pb[i]);
        CHECK(11, mac_rd() == ref);

        mac_clr();
        for (int i = 0; i < N / 4; i++) {
            if (i & 1) {
                mac4(pa[i], pb[i]);
            } else {
                for (int k = 0; k < 4; k++)
                    mac1((uint32_t)va[4 * i + k], (uint32_t)vb[4 * i + k]);
            }
        }
        CHECK(12, mac_rd() == ref);
    }

    /* wrap from C: 32768 * 65536 = 2^31 */
    mac_clr();
    for (int i = 0; i < 32768; i++) mac4(0x80808080u, 0x80808080u);
    CHECK(20, (uint32_t)mac_rd() == 0x80000000u);
    mac4(0x80808080u, 0x80808080u);
    CHECK(21, (uint32_t)mac_rd() == 0x80010000u);

    print_str("mac_c ok\n");
    return 0;
fail:
    print_str("mac_c FAIL ");
    print_dec(fail_id);
    print_char('\n');
    return fail_id;
}
