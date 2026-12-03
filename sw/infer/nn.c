#include "nn.h"
#include "model.h"

int8_t requant(int32_t acc, int shift)
{
    if (shift > 0)
        acc = (acc + (1 << (shift - 1))) >> shift;   /* GCC: >> on int32 is arithmetic */
    if (acc < 0)   acc = 0;
    if (acc > 127) acc = 127;
    return (int8_t)acc;
}

void dense(const int8_t *w, const int32_t *b, const int8_t *x, int n_in, int n_out, int32_t *out)
{
    for (int j = 0; j < n_out; j++)
        out[j] = b[j] + dot_s8(&w[j * n_in], x, n_in);
}

int argmax(const int32_t *v, int n)
{
    int best = 0;
    for (int k = 1; k < n; k++)
        if (v[k] > v[best])
            best = k;
    return best;
}

int infer(const int8_t *x, int32_t acc1[64], int8_t h[64], int32_t acc2[10])
{
    dense(&model_w1[0][0], model_b1, x, MODEL_IN, MODEL_HIDDEN, acc1);
    for (int j = 0; j < MODEL_HIDDEN; j++)
        h[j] = requant(acc1[j], MODEL_SHIFT);
    dense(&model_w2[0][0], model_b2, h, MODEL_HIDDEN, MODEL_OUT, acc2);
    return argmax(acc2, MODEL_OUT);
}
