### Inference on the CPU (Verilator, 100 MNIST test images)

| Variant | Cycles / inference (mean) | min … max | Dot-product cycles (mean) | Dot share | Speed-up (inference) | Speed-up (dot) | Exact match vs reference | Correct (100 images, on CPU) | Int8 accuracy (10,000 images) |
|---|---:|---:|---:|---:|---:|---:|---|---:|---:|
| sw | 613,165.6 | 504,246 … 760,980 | 610,754.2 | 99.6% | 1.00× | 1.00× | 13,900 values, all equal | 98/100 | 96.55% |
| mac1 | 188,770.4 | 188,766 … 188,776 | 186,357.0 | 98.7% | 3.25× | 3.28× | 13,900 values, all equal | 98/100 | 96.55% |
| mac4 | 57,670.4 | 57,666 … 57,676 | 55,257.0 | 95.8% | 10.63× | 11.05× | 13,900 values, all equal | 98/100 | 96.55% |

Counter-read overhead (9 cycles) is subtracted from every measurement. Float model accuracy on the same 10,000 images: 96.60%.

### Synthesis and place-and-route (no board)

Target: Lattice ECP5 LFE5U-25F CABGA381 speed 6 (no board; P&R constraint 30 MHz, seed 1); tools: Yosys 0.52 (git sha1 fee39a3284c90249e1d9684cf6944ffbbcbb8f90); "nextpnr-ecp5" -- Next Generation Place and Route (Version 0.9-3).

| Configuration | Fmax (MHz) | Program | Inference latency at Fmax (ms) | LUT4 | Flip-flops | DSP (MULT18X18D) | Block RAM (DP16KD) |
|---|---:|---|---:|---:|---:|---:|---:|
| Without MAC | 34.49 | sw | 17.78 | 2,210 | 153 | 0 | 32 |
| With MAC | 34.53 | mac1 | 5.47 | 2,532 | 185 | 4 | 32 |
| With MAC | 34.53 | mac4 | 1.67 | 2,532 | 185 | 4 | 32 |

Latency = mean cycles per inference / Fmax. Resource counts are post-place-and-route utilisation from nextpnr (device totals: LUT4 24,288, FF 24,288, MULT18X18D 28, DP16KD 56).

