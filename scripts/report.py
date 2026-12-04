#!/usr/bin/env python3
"""Extract synthesis / place-and-route numbers from the tool reports.

usage: report.py <build_dir>

Reads, for cfg in soc_nomac, soc_mac:
  synth/<cfg>.report.json   nextpnr-ecp5 --report (post-P&R utilisation, Fmax)
  synth/<cfg>.stat.json     yosys `stat -json` (cells after synth_ecp5)
  synth/<cfg>.settings      device/package/speed/constraint used
Writes synth/<cfg>.json and prints a summary. Every number is copied from a
tool report; nothing is estimated. Exits non-zero if a report is missing,
if the RAM was not mapped to block RAM, or if timing was not met at the
constraint.
"""
import json
import os
import subprocess
import sys

CFGS = ("soc_nomac", "soc_mac")


def tool_version(cmd):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, check=False)
        return (p.stdout + p.stderr).strip().splitlines()[0]   # nextpnr prints to stderr
    except (OSError, IndexError):
        return "unknown"


def yosys_cells(stat):
    """Cell counts of the top module from `stat -json`."""
    mods = stat.get("modules", {})
    top = mods.get("\\synth_top") or mods.get("synth_top")
    if top is None:
        top = stat.get("design", {})
    return {k.lstrip("\\$"): v for k, v in top.get("num_cells_by_type", {}).items()}


def main():
    build = sys.argv[1]
    d = os.path.join(build, "synth")
    versions = f"{tool_version(['yosys', '-V'])}; {tool_version(['nextpnr-ecp5', '--version'])}"
    ok = True
    for cfg in CFGS:
        with open(os.path.join(d, f"{cfg}.report.json")) as fh:
            rep = json.load(fh)
        with open(os.path.join(d, f"{cfg}.stat.json")) as fh:
            stat = json.load(fh)
        with open(os.path.join(d, f"{cfg}.settings")) as fh:
            dev, pkg, speed, mhz, seed = fh.read().split()

        util = rep["utilization"]
        used = lambda k: int(util.get(k, {}).get("used", 0))
        fmax = rep["fmax"]
        # single clock domain: take the (only) clock entry
        if len(fmax) != 1:
            print(f"FAIL {cfg}: expected one clock in the timing report, got {list(fmax)}")
            ok = False
        clk = next(iter(fmax.values()))
        cells = yosys_cells(stat)

        res = {
            "config": cfg,
            "target": f"Lattice ECP5 LFE5U-{dev.upper().replace('K', 'F')} {pkg} speed {speed} "
                      f"(no board; P&R constraint {mhz} MHz, seed {seed})",
            "tools": versions,
            "fmax_mhz": float(clk["achieved"]),
            "constraint_mhz": float(clk["constraint"]),
            "luts": used("TRELLIS_COMB"),
            "ffs": used("TRELLIS_FF"),
            "dsps": used("MULT18X18D"),
            "brams": used("DP16KD"),
            "lutram": used("TRELLIS_RAMW"),
            "available": {k: int(v.get("available", 0)) for k, v in util.items()},
            "yosys_cells": cells,
        }
        with open(os.path.join(d, f"{cfg}.json"), "w") as fh:
            json.dump(res, fh, indent=2)

        print(f"{cfg}: Fmax {res['fmax_mhz']:.2f} MHz (constraint {res['constraint_mhz']:.0f}), "
              f"LUT4 {res['luts']}, FF {res['ffs']}, MULT18X18D {res['dsps']}, DP16KD {res['brams']}")
        print(f"    yosys cells: " + ", ".join(f"{k} {v}" for k, v in sorted(cells.items())))
        # 64 KB RAM must be block RAM: 64 KB = 512 Kbit needs at least 32 DP16KD (16 Kbit data each)
        if res["brams"] < 32:
            print(f"FAIL {cfg}: only {res['brams']} DP16KD -- RAM was not mapped to block RAM")
            ok = False
        if res["fmax_mhz"] < res["constraint_mhz"]:
            print(f"FAIL {cfg}: timing not met ({res['fmax_mhz']:.2f} < {res['constraint_mhz']:.0f} MHz)")
            ok = False
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
