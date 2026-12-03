#!/usr/bin/env python3
"""Post-training quantisation of the float MLP to the integer model used by
ref_model.py.

  inputs   x_q = round(x * 127), scale s_x = 1/127              (0..127)
  weights  symmetric per-tensor int8: w_q = round(w / s_w), s_w = max|w| / 127
  bias 1   b1_q = round(b1 / (s_x * s_w1))                      (int32)
  hidden   h_q = clamp(requant(acc1, shift), 0, 127)
           s_h = s_x * s_w1 * 2^shift  (power-of-two requantisation, no multiplier)
  bias 2   b2_q = round(b2 / (s_h * s_w2))                      (int32)
  output   argmax of int32 acc2

The shift is chosen by calibration: the value in 0..20 that gives the best
int8 accuracy on 10,000 *training* images (the test set is never used to
choose it). Ties go to the smaller shift.

Writes ml/out/model_q.npz and ml/out/quant.json.
"""
import json
import os

import numpy as np

import mnist
import ref_model

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "out")
N_CALIB = 10000


def quantize_weights(w):
    s = float(np.max(np.abs(w))) / 127.0
    q = np.clip(np.round(w / s), -127, 127).astype(np.int8)
    return q, s


def build(f, shift):
    s_x = 1.0 / 127.0
    w1_q, s_w1 = quantize_weights(f["w1"])
    w2_q, s_w2 = quantize_weights(f["w2"])
    b1_q = np.round(f["b1"].astype(np.float64) / (s_x * s_w1)).astype(np.int32)
    s_h = s_x * s_w1 * (2.0 ** shift)
    b2_q = np.round(f["b2"].astype(np.float64) / (s_h * s_w2)).astype(np.int32)
    params = {"w1": w1_q, "b1": b1_q, "w2": w2_q, "b2": b2_q, "shift": np.int32(shift)}
    scales = {"s_x": s_x, "s_w1": s_w1, "s_w2": s_w2, "s_h": s_h}
    return params, scales


def main():
    with np.load(os.path.join(OUT_DIR, "float_model.npz")) as z:
        f = {k: z[k] for k in ("w1", "b1", "w2", "b2")}

    img, lbl = mnist.load("train")
    xc = mnist.input_q(img[-N_CALIB:])
    yc = lbl[-N_CALIB:].astype(np.int64)

    results = []
    print("calibration on the last 10,000 training images:")
    for shift in range(0, 21):
        params, _ = build(f, shift)
        try:
            acc = float(np.mean(ref_model.forward(xc, params)["pred"] == yc))
        except OverflowError:
            acc = -1.0
        results.append((shift, acc))
        print(f"  shift {shift:2d}: {100 * acc:6.2f}%" if acc >= 0 else f"  shift {shift:2d}: overflow")

    best_shift = max(results, key=lambda r: (r[1], -r[0]))[0]
    params, scales = build(f, best_shift)
    ref_model.check_params(params)

    np.savez(os.path.join(OUT_DIR, "model_q.npz"), **params)
    meta = {
        "shift": best_shift,
        "scales": scales,
        "calibration": {"images": "last 10000 training images",
                        "accuracy_by_shift": {str(s): a for s, a in results}},
        "w1_range": [int(params["w1"].min()), int(params["w1"].max())],
        "w2_range": [int(params["w2"].min()), int(params["w2"].max())],
        "b1_range": [int(params["b1"].min()), int(params["b1"].max())],
        "b2_range": [int(params["b2"].min()), int(params["b2"].max())],
    }
    with open(os.path.join(OUT_DIR, "quant.json"), "w") as fh:
        json.dump(meta, fh, indent=2)
    print(f"chosen shift = {best_shift}; wrote ml/out/model_q.npz and ml/out/quant.json")


if __name__ == "__main__":
    main()
