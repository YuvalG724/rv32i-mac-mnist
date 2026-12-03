/* Integer MLP inference: the C mirror of ml/ref_model.py. */
#ifndef NN_H
#define NN_H

#include <stdint.h>

/* Variant-specific: sum_{i<n} a[i] * b[i] as a wrapping int32.
 * a and b are 4-byte aligned; n is a multiple of 4. */
int32_t dot_s8(const int8_t *a, const int8_t *b, int n);

/* Round-half-up arithmetic shift, then clamp to 0..127 (shift 0 = clamp only). */
int8_t requant(int32_t acc, int shift);

/* out[j] = b[j] + dot(w[j][:], x) for j < n_out. */
void dense(const int8_t *w, const int32_t *b, const int8_t *x, int n_in, int n_out, int32_t *out);

/* Index of the first maximum. */
int argmax(const int32_t *v, int n);

/* Full network. Fills every intermediate and returns the predicted class. */
int infer(const int8_t *x, int32_t acc1[64], int8_t h[64], int32_t acc2[10]);

#endif
