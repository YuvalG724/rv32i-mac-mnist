#!/usr/bin/env python3
"""Self-checks for the integer reference model and the exported headers.
Exits non-zero on any failure."""
import ast
import os
import re
import sys
from fractions import Fraction

import numpy as np

import mnist
import ref_model

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
failures = []


def check(name, cond, detail=""):
    if not cond:
        failures.append(name)
        print(f"FAIL {name} {detail}")
    else:
        print(f"ok   {name}")


def test_requant():
    rq = lambda a, s: int(ref_model.requant(np.array([a]), s)[0])
    cases = [
        # (acc, shift, expected)
        (0, 0, 0), (5, 0, 5), (-5, 0, 0), (200, 0, 127),          # shift = 0: clamp only
        (3, 1, 2), (2, 1, 1), (1, 1, 1), (-1, 1, 0), (-3, 1, 0),  # round half up, then clamp
        (255, 1, 127), (254, 1, 127), (252, 1, 126),
        (255, 9, 0), (256, 9, 1), (767, 9, 1), (768, 9, 2),
        (-256, 9, 0), (-257, 9, 0), (127 * 512 + 255, 9, 127), (127 * 512 + 256, 9, 127),
        (126 * 512 + 256, 9, 127), (126 * 512 + 255, 9, 126),
        (65023, 9, 127), (1 << 30, 9, 127), (-(1 << 31) + 256, 9, 0),
    ]
    bad = [(a, s, e, rq(a, s)) for a, s, e in cases if rq(a, s) != e]
    check("requant hand-computed cases", not bad, str(bad))
    # arithmetic (not logical) shift for negatives: (-1024 + 256) >> 9 = -2 -> clamp 0,
    # but before clamping the shift itself must be arithmetic:
    check("numpy >> is arithmetic", int(np.array([-768], dtype=np.int64)[0] >> 9) == -2)
    try:
        ref_model.requant(np.array([ref_model.INT32_MAX]), 9)
        check("requant rounding overflow detected", False)
    except OverflowError:
        check("requant rounding overflow detected", True)


def test_integer_only_source():
    src = open(os.path.join(HERE, "ref_model.py")).read()
    tree = ast.parse(src)
    floats = [n.value for n in ast.walk(tree) if isinstance(n, ast.Constant) and isinstance(n.value, float)]
    divs = [n for n in ast.walk(tree) if isinstance(n, ast.BinOp) and isinstance(n.op, ast.Div)]
    names = [n.attr for n in ast.walk(tree) if isinstance(n, ast.Attribute)]
    check("ref_model has no float literals", not floats, str(floats))
    check("ref_model has no true division", not divs)
    check("ref_model uses no float dtypes", not any(a.startswith("float") for a in names))
    try:
        ref_model.forward(np.zeros(196, dtype=np.float32), ref_model.load_params(os.path.join(HERE, "out", "model_q.npz")))
        check("float input rejected", False)
    except TypeError:
        check("float input rejected", True)


def loop_forward(x, p):
    """Independent pure-Python-int implementation."""
    w1, b1, w2, b2, shift = (p["w1"].tolist(), p["b1"].tolist(), p["w2"].tolist(),
                             p["b2"].tolist(), int(p["shift"]))
    acc1 = [b1[j] + sum(w1[j][i] * x[i] for i in range(196)) for j in range(64)]
    h = []
    for a in acc1:
        if shift > 0:
            a = (a + (1 << (shift - 1))) >> shift
        h.append(min(max(a, 0), 127))
    acc2 = [b2[k] + sum(w2[k][j] * h[j] for j in range(64)) for k in range(10)]
    best = 0
    for k in range(1, 10):
        if acc2[k] > acc2[best]:
            best = k
    return acc1, h, acc2, best


def test_against_loops(p):
    img, _ = mnist.load("test")
    x = mnist.input_q(img[:50])
    out = ref_model.forward(x, p)
    bad = 0
    for n in range(50):
        a1, h, a2, pred = loop_forward(x[n].tolist(), p)
        if (a1 != out["acc1"][n].tolist() or h != out["h"][n].tolist()
                or a2 != out["acc2"][n].tolist() or pred != int(out["pred"][n])):
            bad += 1
    check("vectorised model == independent loop model (50 images, all intermediates)", bad == 0, f"{bad} differ")
    # shift = 0 path end to end
    p0 = dict(p, shift=np.int32(0))
    out0 = ref_model.forward(x[:5], p0)
    ok = all(loop_forward(x[n].tolist(), p0)[1] == out0["h"][n].tolist() for n in range(5))
    check("shift = 0 end to end", ok)


def test_ties_and_overflow(p):
    q = {k: np.array(v) for k, v in p.items()}
    q["w2"] = np.zeros((10, 64), dtype=np.int8)
    q["b2"] = np.array([5, 7, 7, 1, 7, 0, 0, 0, 0, 0], dtype=np.int32)
    pred = int(ref_model.forward(np.zeros(196, dtype=np.int64), q)["pred"])
    check("argmax ties resolve to the first maximum", pred == 1, f"pred={pred}")
    q = {k: np.array(v) for k, v in p.items()}
    q["b1"] = np.full(64, ref_model.INT32_MAX - 10, dtype=np.int64)
    try:
        ref_model.forward(np.full(196, 127), q)
        check("int32 overflow in acc1 detected", False)
    except OverflowError:
        check("int32 overflow in acc1 detected", True)


def test_input_quantisation():
    s = np.arange(0, 1021)
    q = (127 * s + 510) // 1020
    exact = [int(Fraction(int(v) * 127, 1020) + Fraction(1, 2)) for v in s]   # floor(x + 1/2)
    check("input quantisation == round-half-up(avg/255*127) for every pooled sum",
          q.tolist() == exact)
    img, _ = mnist.load("test")
    xq = mnist.input_q(img[:10])
    check("inputs within 0..127", xq.min() >= 0 and xq.max() <= 127)


def parse_c_array(text, name):
    m = re.search(r"static const (\w+) " + name + r"((?:\[\d+\])+) (__attribute__\(\(aligned\(4\)\)\)) = \{(.*?)\};",
                  text, re.S)
    if not m:
        return None, None
    dims = [int(d) for d in re.findall(r"\[(\d+)\]", m.group(2))]
    vals = np.array([int(v) for v in re.findall(r"-?\d+", m.group(4))], dtype=np.int64)
    return vals.reshape(dims), m.group(1)


def test_headers(p):
    model_h = open(os.path.join(ROOT, "sw", "model", "model.h")).read()
    for name, key, ctype in (("model_w1", "w1", "int8_t"), ("model_b1", "b1", "int32_t"),
                             ("model_w2", "w2", "int8_t"), ("model_b2", "b2", "int32_t")):
        arr, t = parse_c_array(model_h, name)
        check(f"model.h {name} present, aligned(4), {ctype}", arr is not None and t == ctype)
        if arr is not None:
            check(f"model.h {name} matches model_q.npz", np.array_equal(arr, p[key].astype(np.int64)))
    m = re.search(r"#define MODEL_SHIFT\s+(\d+)", model_h)
    check("model.h MODEL_SHIFT matches", m is not None and int(m.group(1)) == int(p["shift"]))

    imgs_h = open(os.path.join(ROOT, "sw", "model", "test_images.h")).read()
    arr, t = parse_c_array(imgs_h, "test_images")
    img, lbl = mnist.load("test")
    n = arr.shape[0] if arr is not None else 0
    check("test_images.h holds 100 images", n == 100)
    if arr is not None:
        check("test_images.h == input_q(first 100 test images)", np.array_equal(arr, mnist.input_q(img[:n])))
    lab, t = parse_c_array(imgs_h, "test_labels")
    check("test_labels match", lab is not None and np.array_equal(lab, lbl[:n].astype(np.int64)))
    check("row lengths are multiples of 4 (word access)", 196 % 4 == 0 and 64 % 4 == 0)


def main():
    p = ref_model.load_params(os.path.join(HERE, "out", "model_q.npz"))
    test_requant()
    test_integer_only_source()
    test_input_quantisation()
    test_against_loops(p)
    test_ties_and_overflow(p)
    test_headers(p)
    if failures:
        print(f"FAIL test_ref_model: {len(failures)} failure(s)")
        sys.exit(1)
    print("PASS test_ref_model")


if __name__ == "__main__":
    main()
