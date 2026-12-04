#!/usr/bin/env python3
"""Compare the output of a C inference run with the integer reference model.

usage: check_infer.py <program_output.txt> [--name NAME] [--json OUT.json]

Every acc1, h, acc2 and pred value of every image must match ref_model.py
exactly, all images must be present, and the program must finish ("done").
Cycle counts are summarised (and optionally written as JSON); they are
measurements, not checked values. Exits non-zero on any mismatch.
"""
import argparse
import json
import os
import sys

import numpy as np

import mnist
import ref_model

HERE = os.path.dirname(os.path.abspath(__file__))
N_IMAGES = 100


def s32(v):
    v = int(v, 16)
    return v - (1 << 32) if v & 0x80000000 else v


def parse(path):
    images = {}
    done = None
    cur = None
    with open(path) as fh:
        for line in fh:
            parts = line.split()
            if not parts:
                continue
            tag = parts[0]
            if tag == "img":
                cur = {}
                images[int(parts[1])] = cur
            elif tag == "acc1":
                cur["acc1"] = [s32(v) for v in parts[1:]]
            elif tag == "h":
                cur["h"] = [int(v, 16) for v in parts[1:]]
            elif tag == "acc2":
                cur["acc2"] = [s32(v) for v in parts[1:]]
            elif tag == "pred":
                cur["pred"] = int(parts[1])
                cur["label"] = int(parts[3])
            elif tag == "cycles":
                cur["cycles"] = int(parts[1], 16)
            elif tag == "done":
                done = (int(parts[1]), int(parts[2]))
            else:
                raise ValueError(f"unexpected line: {line!r}")
    return images, done


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("output")
    ap.add_argument("--name", default="c")
    ap.add_argument("--json")
    args = ap.parse_args()

    images, done = parse(args.output)
    params = ref_model.load_params(os.path.join(HERE, "out", "model_q.npz"))
    img, lbl = mnist.load("test")
    ref = ref_model.forward(mnist.input_q(img[:N_IMAGES]), params)

    errors = []
    if done is None:
        errors.append("program did not print 'done'")
    if sorted(images) != list(range(N_IMAGES)):
        errors.append(f"expected images 0..{N_IMAGES - 1}, got {len(images)} images")
    n_values = 0
    for n in range(N_IMAGES):
        c = images.get(n)
        if c is None:
            continue
        for key, size in (("acc1", 64), ("h", 64), ("acc2", 10)):
            got = c.get(key)
            exp = ref[key][n].tolist()
            if got is None or len(got) != size:
                errors.append(f"img {n}: {key} missing or wrong length")
                continue
            n_values += size
            if got != exp:
                idx = next(i for i in range(size) if got[i] != exp[i])
                errors.append(f"img {n}: {key}[{idx}] = {got[idx]}, reference {exp[idx]}")
        n_values += 1
        if c.get("pred") != int(ref["pred"][n]):
            errors.append(f"img {n}: pred {c.get('pred')}, reference {int(ref['pred'][n])}")
        if c.get("label") != int(lbl[n]):
            errors.append(f"img {n}: label {c.get('label')}, MNIST {int(lbl[n])}")

    ref_correct = int(np.sum(ref["pred"] == lbl[:N_IMAGES]))
    if done is not None and done != (ref_correct, N_IMAGES):
        errors.append(f"program reports {done[0]}/{done[1]} correct, reference {ref_correct}/{N_IMAGES}")

    cycles = [images[n]["cycles"] for n in sorted(images) if "cycles" in images[n]]
    if errors:
        for e in errors[:20]:
            print("MISMATCH", e)
        print(f"FAIL {args.name}: {len(errors)} error(s)")
        sys.exit(1)

    summary = {
        "variant": args.name,
        "images": N_IMAGES,
        "values_compared": n_values,
        "correct": ref_correct,
        "cycles_min": min(cycles),
        "cycles_max": max(cycles),
        "cycles_mean": sum(cycles) / len(cycles),
        "cycles_per_image": cycles,
        "preds": [images[n]["pred"] for n in range(N_IMAGES)],
    }
    if args.json:
        with open(args.json, "w") as fh:
            json.dump(summary, fh, indent=2)
    print(f"PASS {args.name}: {N_IMAGES} images, {n_values} values match the reference exactly; "
          f"{ref_correct}/{N_IMAGES} correct; cycles/inference min {min(cycles)} "
          f"mean {summary['cycles_mean']:.1f} max {max(cycles)}")


if __name__ == "__main__":
    main()
