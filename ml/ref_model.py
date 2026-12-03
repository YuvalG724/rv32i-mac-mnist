"""Integer-only reference model. This is the source of truth for every
inference result: the C implementations must match it bit for bit.

    acc1[j]  = b1[j] + sum_i w1[j][i] * x[i]                 (int32)
    h[j]     = clamp(requant(acc1[j], shift), 0, 127)        (int8 range)
    acc2[k]  = b2[k] + sum_j w2[k][j] * h[j]                 (int32)
    pred     = argmax_k acc2[k]  (first maximum wins on ties)

    requant(a, s) = (a + (1 << (s - 1))) >> s   for s > 0 (arithmetic shift)
                  = a                            for s = 0

No floating point is used anywhere in this file. All arithmetic is done in
int64 and checked to stay within int32, so the C code (int32) cannot
overflow where this model does not.
"""
import numpy as np

INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


def _check_int(a, name):
    a = np.asarray(a)
    if not np.issubdtype(a.dtype, np.integer):
        raise TypeError(f"{name} must be an integer array, got {a.dtype}")
    return a.astype(np.int64)


def _check_int32(a, name):
    if a.size and (a.min() < INT32_MIN or a.max() > INT32_MAX):
        raise OverflowError(f"{name} leaves the int32 range")
    return a


def requant(acc, shift):
    """Round-half-up arithmetic right shift, then clamp to 0..127."""
    acc = _check_int(acc, "acc")
    shift = int(shift)
    if shift < 0 or shift > 30:
        raise ValueError("shift must be in 0..30")
    if shift > 0:
        acc = _check_int32(acc + (1 << (shift - 1)), "requant rounding")
        acc = acc >> shift          # numpy >> on signed ints is arithmetic
    return np.clip(acc, 0, 127)


def check_params(p):
    w1 = _check_int(p["w1"], "w1"); w2 = _check_int(p["w2"], "w2")
    b1 = _check_int(p["b1"], "b1"); b2 = _check_int(p["b2"], "b2")
    assert w1.shape == (64, 196) and w2.shape == (10, 64)
    assert b1.shape == (64,) and b2.shape == (10,)
    for w, n in ((w1, "w1"), (w2, "w2")):
        if w.min() < -128 or w.max() > 127:
            raise ValueError(f"{n} outside int8")
    _check_int32(b1, "b1"); _check_int32(b2, "b2")
    return w1, b1, w2, b2, int(p["shift"])


def forward(x, p):
    """x: int [N,196] or [196] in 0..127. Returns dict of int64 arrays:
    acc1 [N,64], h [N,64], acc2 [N,10], pred [N]."""
    w1, b1, w2, b2, shift = check_params(p)
    x = _check_int(x, "x")
    single = x.ndim == 1
    x = np.atleast_2d(x)
    if x.min() < 0 or x.max() > 127:
        raise ValueError("inputs must be in 0..127")
    acc1 = _check_int32(x @ w1.T + b1, "acc1")
    h = requant(acc1, shift)
    acc2 = _check_int32(h @ w2.T + b2, "acc2")
    pred = np.argmax(acc2, axis=1)        # first maximum on ties
    out = {"acc1": acc1, "h": h, "acc2": acc2, "pred": pred}
    if single:
        out = {k: v[0] for k, v in out.items()}
    return out


def load_params(path):
    with np.load(path) as z:
        return {k: z[k] for k in ("w1", "b1", "w2", "b2", "shift")}
