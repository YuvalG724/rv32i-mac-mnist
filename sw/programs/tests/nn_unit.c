/* C unit test for requant() and argmax() in sw/infer/nn.c, using the same
 * hand-computed cases as ml/test_ref_model.py (including shift = 0), plus
 * dot_s8 on extreme int8 values. */
#include "lib.h"
#include "nn.h"

#define CHECK(id, cond) do { if (!(cond)) { fail_id = (id); goto fail; } } while (0)

struct rq_case { int32_t acc; int shift; int8_t exp; };

static const struct rq_case cases[] = {
    {0, 0, 0}, {5, 0, 5}, {-5, 0, 0}, {200, 0, 127},
    {3, 1, 2}, {2, 1, 1}, {1, 1, 1}, {-1, 1, 0}, {-3, 1, 0},
    {255, 1, 127}, {254, 1, 127}, {252, 1, 126},
    {255, 9, 0}, {256, 9, 1}, {767, 9, 1}, {768, 9, 2},
    {-256, 9, 0}, {-257, 9, 0}, {127 * 512 + 255, 9, 127}, {127 * 512 + 256, 9, 127},
    {126 * 512 + 256, 9, 127}, {126 * 512 + 255, 9, 126},
    {65023, 9, 127}, {1 << 30, 9, 127}, {INT32_MIN + 256, 9, 0},
};

static int8_t va[64] __attribute__((aligned(4)));
static int8_t vb[64] __attribute__((aligned(4)));

int main(void)
{
    int fail_id = 0;
    for (unsigned i = 0; i < sizeof cases / sizeof cases[0]; i++)
        CHECK(1 + (int)i, requant(cases[i].acc, cases[i].shift) == cases[i].exp);

    static const int32_t t1[] = {5, 7, 7, 1, 7, 0, 0, 0, 0, 0};
    CHECK(100, argmax(t1, 10) == 1);                          /* first maximum wins */
    static const int32_t t2[] = {-9, -3, -3, -8, -100, -3, -50, -4, -7, -6};
    CHECK(101, argmax(t2, 10) == 1);
    static const int32_t t3[] = {INT32_MIN, INT32_MIN, 0, 0, 0, 0, 0, 0, 0, INT32_MAX};
    CHECK(102, argmax(t3, 10) == 9);

    /* dot_s8 extremes: 64 * (-128 * -128) = 1048576, 64 * (127 * -128) = -1040384 */
    for (int i = 0; i < 64; i++) { va[i] = -128; vb[i] = -128; }
    CHECK(200, dot_s8(va, vb, 64) == 1048576);
    for (int i = 0; i < 64; i++) va[i] = 127;
    CHECK(201, dot_s8(va, vb, 64) == -1040384);
    for (int i = 0; i < 64; i++) { va[i] = (int8_t)(i - 32); vb[i] = (int8_t)(3 - i); }
    int32_t ref = 0;
    for (int i = 0; i < 64; i++) ref += (i - 32) * (3 - i);   /* plain C reference */
    CHECK(202, dot_s8(va, vb, 64) == ref);
    CHECK(203, dot_s8(va, vb, 4) == (-32 * 3) + (-31 * 2) + (-30 * 1) + 0);
    CHECK(204, dot_s8(va, vb, 0) == 0);

    print_str("nn_unit ok\n");
    return 0;
fail:
    print_str("nn_unit FAIL ");
    print_dec(fail_id);
    print_char('\n');
    return fail_id;
}
