#!/usr/bin/env python3
"""Float and int8 accuracy on all 10,000 MNIST test images.

Float: NumPy float32 forward pass of ml/out/float_model.npz on the exact
pooled inputs. Int8: ref_model.py (integer only) on the quantised inputs.
Writes ml/out/metrics.json. Exits non-zero if the drop exceeds the target
(1 percentage point) or if --check finds the stored metrics out of date.
"""
import argparse
import json
import os
import sys

import numpy as np

import mnist
import ref_model

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "out")
MAX_DROP_PP = 1.0


def float_forward(f, x):
    h = np.maximum(x @ f["w1"].T + f["b1"], 0.0)
    return h @ f["w2"].T + f["b2"]


def compute():
    img, lbl = mnist.load("test")
    y = lbl.astype(np.int64)
    with np.load(os.path.join(OUT_DIR, "float_model.npz")) as z:
        f = {k: z[k] for k in ("w1", "b1", "w2", "b2")}
    float_correct = int(np.sum(np.argmax(float_forward(f, mnist.input_float(img)), 1) == y))
    params = ref_model.load_params(os.path.join(OUT_DIR, "model_q.npz"))
    int8_correct = int(np.sum(ref_model.forward(mnist.input_q(img), params)["pred"] == y))
    n = int(len(y))
    return {
        "test_images": n,
        "float_correct": float_correct,
        "int8_correct": int8_correct,
        "float_accuracy_pct": round(100.0 * float_correct / n, 2),
        "int8_accuracy_pct": round(100.0 * int8_correct / n, 2),
        "drop_pp": round(100.0 * (float_correct - int8_correct) / n, 2),
        "shift": int(params["shift"]),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true",
                    help="recompute and compare with the stored metrics.json instead of writing it")
    args = ap.parse_args()

    m = compute()
    path = os.path.join(OUT_DIR, "metrics.json")
    print(f"float accuracy: {m['float_correct']}/{m['test_images']} = {m['float_accuracy_pct']:.2f}%")
    print(f"int8 accuracy : {m['int8_correct']}/{m['test_images']} = {m['int8_accuracy_pct']:.2f}%")
    print(f"drop          : {m['drop_pp']:.2f} percentage points (target <= {MAX_DROP_PP})")

    ok = True
    if args.check:
        with open(path) as fh:
            stored = json.load(fh)
        if stored != m:
            print(f"FAIL {path} does not match a fresh evaluation:\n  stored {stored}\n  fresh  {m}")
            ok = False
    else:
        with open(path, "w") as fh:
            json.dump(m, fh, indent=2)
        print(f"wrote {path}")
    if m["drop_pp"] > MAX_DROP_PP:
        print(f"FAIL accuracy drop {m['drop_pp']} pp exceeds {MAX_DROP_PP} pp")
        ok = False
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
