#!/usr/bin/env python3
"""Build the benchmark table from simulation output and synthesis reports.

usage: bench.py --build BUILD_DIR [--variants sw mac1 mac4] [--out results.md]

Inputs (all produced by `make bench`):
  BUILD/bench/bench_<v>.verilator.out   cycle measurements (sw/infer/bench.c)
  BUILD/infer/infer_<v>.json            exact-match check of all intermediates
  ml/out/metrics.json                   accuracy on 10,000 test images
  BUILD/synth/<cfg>.json                synthesis/P&R results (scripts/report.py),
                                        if synthesis has been run
Every number in the output comes from one of these files.
"""
import argparse
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def parse_bench(path):
    rows, empty, done = [], None, False
    with open(path) as fh:
        for line in fh:
            p = line.split()
            if not p:
                continue
            if p[0] == "b":
                rows.append({"img": int(p[1], 16), "total": int(p[2], 16),
                             "dot": int(p[3], 16), "pred": int(p[4], 16)})
            elif p[0] == "e":
                empty = int(p[1], 16)
            elif p[0] == "done":
                done = True
    if not done or empty is None or len(rows) != 100:
        sys.exit(f"{path}: incomplete benchmark output")
    return rows, empty


def mean(v):
    return sum(v) / len(v)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--build", default=os.path.join(ROOT, "build"))
    ap.add_argument("--variants", nargs="+", default=["sw", "mac1", "mac4"])
    ap.add_argument("--out", default=None)
    args = ap.parse_args()

    with open(os.path.join(ROOT, "ml", "out", "metrics.json")) as fh:
        metrics = json.load(fh)

    res = {}
    for v in args.variants:
        rows, empty = parse_bench(os.path.join(args.build, "bench", f"bench_{v}.verilator.out"))
        with open(os.path.join(args.build, "infer", f"infer_{v}.json")) as fh:
            chk = json.load(fh)
        # The benchmark program must classify exactly like the checked run.
        bench_preds = [r["pred"] for r in rows]
        if bench_preds != chk["preds"]:
            sys.exit(f"{v}: benchmark predictions differ from the checked inference run")
        res[v] = {
            "total": mean([r["total"] - empty for r in rows]),
            "dot": mean([r["dot"] - empty for r in rows]),
            "total_min": min(r["total"] - empty for r in rows),
            "total_max": max(r["total"] - empty for r in rows),
            "correct100": chk["correct"],
            "values": chk["values_compared"],
            "empty": empty,
        }
    base = res[args.variants[0]]

    out = []
    out.append("### Inference on the CPU (Verilator, 100 MNIST test images)\n")
    out.append("| Variant | Cycles / inference (mean) | min … max | Dot-product cycles (mean) "
               "| Dot share | Speed-up (inference) | Speed-up (dot) | Exact match vs reference "
               "| Correct (100 images, on CPU) | Int8 accuracy (10,000 images) |")
    out.append("|---|---:|---:|---:|---:|---:|---:|---|---:|---:|")
    for v in args.variants:
        r = res[v]
        out.append(
            f"| {v} | {r['total']:,.1f} | {r['total_min']:,} … {r['total_max']:,} | {r['dot']:,.1f} "
            f"| {100 * r['dot'] / r['total']:.1f}% | {base['total'] / r['total']:.2f}× "
            f"| {base['dot'] / r['dot']:.2f}× | {r['values']:,} values, all equal "
            f"| {r['correct100']}/100 | {metrics['int8_accuracy_pct']:.2f}% |")
    out.append("")
    out.append(f"Counter-read overhead ({base['empty']} cycles) is subtracted from every measurement. "
               f"Float model accuracy on the same 10,000 images: {metrics['float_accuracy_pct']:.2f}%.")
    out.append("")

    synth_dir = os.path.join(args.build, "synth")
    cfgs = [("soc_nomac", "Without MAC"), ("soc_mac", "With MAC")]
    if all(os.path.exists(os.path.join(synth_dir, f"{c}.json")) for c, _ in cfgs):
        out.append("### Synthesis and place-and-route (no board)\n")
        syn = {}
        for c, _ in cfgs:
            with open(os.path.join(synth_dir, f"{c}.json")) as fh:
                syn[c] = json.load(fh)
        out.append(f"Target: {syn['soc_mac']['target']}; tools: {syn['soc_mac']['tools']}.\n")
        out.append("| Configuration | Fmax (MHz) | Program | Inference latency at Fmax (ms) "
                   "| LUT4 | Flip-flops | DSP (MULT18X18D) | Block RAM (DP16KD) |")
        out.append("|---|---:|---|---:|---:|---:|---:|---:|")
        rows_syn = [("soc_nomac", "Without MAC", ["sw"]),
                    ("soc_mac", "With MAC", [v for v in args.variants if v != "sw"])]
        for c, label, progs in rows_syn:
            s = syn[c]
            for prog in progs:
                lat_ms = res[prog]["total"] / s["fmax_mhz"] / 1000.0
                out.append(f"| {label} | {s['fmax_mhz']:.2f} | {prog} | {lat_ms:.2f} | {s['luts']:,} "
                           f"| {s['ffs']:,} | {s['dsps']} | {s['brams']} |")
        out.append("")
        out.append("Latency = mean cycles per inference / Fmax. Resource counts are post-place-and-route "
                   f"utilisation from nextpnr (device totals: LUT4 {syn['soc_mac']['available'].get('TRELLIS_COMB', 0):,}, "
                   f"FF {syn['soc_mac']['available'].get('TRELLIS_FF', 0):,}, "
                   f"MULT18X18D {syn['soc_mac']['available'].get('MULT18X18D', 0)}, "
                   f"DP16KD {syn['soc_mac']['available'].get('DP16KD', 0)}).")
        out.append("")
    else:
        out.append("_Synthesis results not available: run `make synth` (needs yosys and nextpnr-ecp5)._\n")

    text = "\n".join(out)
    print(text)
    if args.out:
        with open(args.out, "w") as fh:
            fh.write(text + "\n")
        with open(os.path.splitext(args.out)[0] + ".json", "w") as fh:
            json.dump(res, fh, indent=2)


if __name__ == "__main__":
    main()
