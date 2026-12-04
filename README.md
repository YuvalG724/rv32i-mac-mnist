# RV32I CPU with an int8 MAC accelerator

A small multi-cycle RV32I CPU in Verilog-2001 with a custom multiply-accumulate (MAC) unit. It runs int8 MNIST digit classification written in C. Three builds of the same C program are compared:

- **sw**: the dot product uses plain C `*`. RV32I has no multiplier, so every product calls libgcc's `__mulsi3`.
- **mac1**: one custom `mac1` instruction per int8 product.
- **mac4**: one custom `mac4` instruction per four int8 products.

All three produce exactly the same numbers as an integer-only Python reference model. Every number in this README comes from a script or a tool report, as listed in [Where the numbers come from](#where-the-numbers-come-from).

## Results

The tables below are copied from [`results/results.md`](results/results.md), which `make results` regenerates.

### Inference on the CPU (Verilator, 100 MNIST test images)

| Variant | Cycles / inference (mean) | min … max | Dot-product cycles (mean) | Dot share | Speed-up (inference) | Speed-up (dot) | Exact match vs reference | Correct (100 images, on CPU) | Int8 accuracy (10,000 images) |
|---|---:|---:|---:|---:|---:|---:|---|---:|---:|
| sw | 613,165.6 | 504,246 … 760,980 | 610,754.2 | 99.6% | 1.00× | 1.00× | 13,900 values, all equal | 98/100 | 96.55% |
| mac1 | 188,770.4 | 188,766 … 188,776 | 186,357.0 | 98.7% | 3.25× | 3.28× | 13,900 values, all equal | 98/100 | 96.55% |
| mac4 | 57,670.4 | 57,666 … 57,676 | 55,257.0 | 95.8% | 10.63× | 11.05× | 13,900 values, all equal | 98/100 | 96.55% |

The 9-cycle overhead of reading the cycle counter is subtracted from every measurement. The float model scores 96.60% on the same 10,000 images.

- **What each column measures.** *Cycles / inference* is one full `infer()` call. *Dot-product cycles* covers only the 74 `dot_s8` calls an inference makes (64 of length 196, then 10 of length 64), including call and loop overhead. Both come from the SoC's hardware cycle counter.
- **Same flags for every variant.** All variants use the same compiler flags (`-march=rv32i -mabi=ilp32 -O2 -mstrict-align`) and the same `nn.c` / `bench.c`. Only the dot-product file differs (`sw/infer/dot_{sw,mac1,mac4}.c`).
- **Why sw timing varies.** The sw time depends on the image: `__mulsi3` stops early when the multiplier is zero, and most MNIST pixels are zero. The MAC variants take a near-constant time.
- **Where the 10,000-image accuracy comes from.** It is computed by the Python reference. The C programs run the first 100 test images and match the reference on every intermediate value, so they would produce the same 96.55%. The full 10,000 were not run on the CPU.

### Synthesis and place-and-route (no board)

These come from Yosys and nextpnr-ecp5 for a Lattice ECP5 LFE5U-25F CABGA381 (speed 6), with no board. The P&R constraint is 30 MHz and the seed is 1. Tools: Yosys 0.52, nextpnr-ecp5 0.9-3.

| Configuration | Fmax (MHz) | Program | Inference latency at Fmax (ms) | LUT4 | Flip-flops | DSP (MULT18X18D) | Block RAM (DP16KD) |
|---|---:|---|---:|---:|---:|---:|---:|
| Without MAC | 34.49 | sw | 17.78 | 2,210 | 153 | 0 | 32 |
| With MAC | 34.53 | mac1 | 5.47 | 2,532 | 185 | 4 | 32 |
| With MAC | 34.53 | mac4 | 1.67 | 2,532 | 185 | 4 | 32 |

Latency is mean cycles per inference divided by Fmax. Resource counts are nextpnr's post-place-and-route utilisation. The device has 24,288 LUT4, 24,288 FF, 28 MULT18X18D and 56 DP16KD.

- **"Without MAC"** is the same RTL built with `HAS_MAC = 0`. The MAC unit is not generated, and custom-0 instructions trap as illegal.
- **RAM maps to block RAM.** The 64 KB unified RAM becomes 32 DP16KD blocks. The register file becomes 32 `TRELLIS_DPR16X4` LUT-RAM cells. `scripts/report.py` fails if the RAM ends up in fewer than 32 DP16KD.
- **Multipliers map to DSP blocks.** Each of the four signed 8×8 multipliers in the MAC unit uses one MULT18X18D. The without-MAC build uses none.
- **The MAC unit does not limit Fmax.** Both configurations reach about 34.5 MHz. A first run with a 50 MHz constraint achieved 34.49 and 34.53 MHz. The critical path in nextpnr's report runs from the block-RAM output (5.61 ns clock-to-out), through instruction decode, the register-file read and the 32-bit address adder, to the RAM address. That path exists because EXEC decodes and executes directly from the synchronous RAM output. The plan was to pipeline mac4 only if it limited timing; it doesn't, so it stays single-cycle.

### Why mac4 gains more than 4× over mac1

mac4 does four products per instruction, **and** it loads four int8 values per memory access (`lw`) instead of one (`lb`). It also needs one loop iteration per four products. The inner loops of `dot_s8`, from `riscv64-unknown-elf-objdump -d build/infer/infer_{mac1,mac4}.elf`:

```
mac1 (one product per iteration)         mac4 (four products per iteration)
  lb    a5,0(a0)                           lw    a4,0(a0)
  lb    a4,0(a1)                           lw    a3,0(a1)
  .insn 4, 0x00e7b00b   # mac1 a5,a4       .insn 4, 0x00d7100b   # mac4 a4,a3
  addi  a0,a0,1                            addi  a5,a5,1
  addi  a1,a1,1                            addi  a0,a0,4
  bne   a0,a2,<loop>                       addi  a1,a1,4
                                           blt   a5,a6,<loop>
```

A load takes 3 cycles and every other instruction takes 2, as checked by the `mmio.S` and `mac.S` tests. So the mac1 loop costs 14 cycles per product, and the mac4 loop 16 cycles per four products, i.e. 4 per product. This agrees with the measured dot-product cycles: 186,357 / 13,184 products = 14.1, and 55,257 / 13,184 = 4.2.

## Block diagram

```
                        +-----------------------------------------------------------+
                        |                           cpu                             |
                        |                                                           |
  mem_rdata ----------->|--+--> decoder ---> control (FSM: FETCH/EXEC/LOADWB/HALT)  |
  (instr in EXEC,       |  |       |                                                |
   load data in LOADWB) |  +--> immgen                                             |
                        |  |                                                        |
                        |  +--> regfile (32x32, x0 = 0) --rs1/rs2--+                |
                        |          ^                               |                |
                        |          |                     +---------+---------+      |
                        |          | rd                  v         v         v      |
                        |      write-back mux  <------  ALU    branch_unit  mac     |
                        |       (ALU | pc+4 | acc |     |      (taken)    (4x 8x8  |
                        |        load data)             |                  signed,  |
                        |          ^                    |                  32-bit   |
                        |          |                    v                  acc)     |
                        |       lsu_load        lsu_store (be, wdata)               |
                        |                                                           |
                        +------- mem_addr / mem_re / mem_we / mem_be / mem_wdata ----+
                                                     |
                               +---------------------+----------------------+
                               |  0x1000_000x                    otherwise  |
                               v                                            v
                        +-------------+                      +-----------------------------+
                        |    mmio     |                      |  ram: 64 KB, 32-bit words,  |
                        | putc, exit, |                      |  byte enables, synchronous  |
                        | cycle ctr,  |                      |  read, $readmemh image      |
                        | tx_ready    |                      +-----------------------------+
                        +-------------+
                     (read data of both is registered: one-cycle latency)
```

### CPU

- **Datapath:** multi-cycle and not pipelined, so a synchronous (block-RAM style) memory works from the start.
- **States:**
  - **FETCH:** present PC to memory.
  - **EXEC:** decode, execute, write rd, update PC; issue the load address or perform the store.
  - **LOADWB:** loads only; align, sign- or zero-extend, write rd.
  - **HALT:** reached on a trap.
- **Cycles per instruction:** 2 for every instruction, including the MAC instructions; 3 for loads.
- **ISA:** all RV32I computational, load, store, branch and jump instructions. `fence` and `fence.i` are no-ops. `x0` always reads zero.
- **Traps:** `ecall`, `ebreak`, illegal instructions, misaligned loads and stores, and misaligned jump/branch targets halt the CPU and raise `trap`, with a cause code for diagnostics. There are no CSRs and no interrupts. The reset PC is 0.
- **Memory:** one single-port unified RAM, 64 KB by default (parameter `SIZE_BYTES`), byte write enables, synchronous read. The program image is loaded from a hex file. Addresses outside RAM wrap around (alias).

### Memory-mapped I/O

| Address | Access | Function |
|---|---|---|
| `0x10000000` | write | Print one character (low byte) |
| `0x10000004` | write | Exit with code; 0 means pass (first write wins) |
| `0x10000008` | read | Free-running 32-bit cycle counter |
| `0x1000000C` | read | TX ready (tied to 1: there is no UART in this build) |

## Custom instruction encoding

All four are R-type with opcode **custom-0 (`0x0B`)** and **funct7 = 0**. There is one signed 32-bit accumulator; it wraps on overflow and resets to 0. Register fields an instruction doesn't use must be `x0`. Any other funct3/funct7, or a non-zero unused field, traps as an illegal instruction.

```
 31      25 24  20 19  15 14  12 11   7 6      0
+----------+------+------+------+------+--------+
| 0000000  | rs2  | rs1  |funct3|  rd  | 0001011|
+----------+------+------+------+------+--------+
```

| funct3 | Name | Operands | Effect |
|---|---|---|---|
| `000` | `mac.clr` | rd = rs1 = rs2 = x0 | `acc = 0` |
| `001` | `mac4 rs1, rs2` | rd = x0 | `acc += Σ_{k=0..3} s8(rs1[8k+7:8k]) · s8(rs2[8k+7:8k])` |
| `010` | `mac.rd rd` | rs1 = rs2 = x0 | `rd = acc` |
| `011` | `mac1 rs1, rs2` | rd = x0 | `acc += s8(rs1[7:0]) · s8(rs2[7:0])` |

The `HAS_MAC` parameter (default 1) removes the unit; custom-0 then traps.

From C, the instructions are called through `volatile` inline-assembly wrappers in [`sw/common/mac.h`](sw/common/mac.h). `volatile` makes GCC keep them in program order:

```c
static inline void mac4(uint32_t a, uint32_t b)
{
    __asm__ volatile(".insn r 0x0B, 1, 0, x0, %0, %1" : : "r"(a), "r"(b));
}
```

## The model

- **Input:** MNIST, average-pooled from 28×28 to 14×14, then quantised to 0..127 with integers only: `x = (127·sum4 + 510) // 1020`.
- **Network:** 196 → 64 (ReLU) → 10, trained with a fixed seed. Retraining reproduces bit-identical weights.
- **Weights:** symmetric per-tensor int8, no zero points. Biases are int32.
- **Hidden requantisation:** add `1 << (shift-1)` (nothing when shift = 0), arithmetic shift right, clamp to 0..127. `shift = 9` was chosen by calibration on 10,000 *training* images.
- **Output:** argmax of the int32 values; on a tie, the first maximum wins.
- **Accuracy on all 10,000 test images:** float 96.60%, int8 96.55%, a drop of 0.05 pp (target ≤ 1 pp). Source: [`ml/out/metrics.json`](ml/out/metrics.json).
- **Source of truth:** [`ml/ref_model.py`](ml/ref_model.py), an integer-only reference. Its tests check that its source contains no float literals, no true division and no float types.
- **Exported to C:** `sw/model/model.h` and `sw/model/test_images.h`, 4-byte-aligned arrays. Weights are stored one row per output neuron, so the dot product reads contiguous memory.

## How to reproduce

**Requirements** (Ubuntu / WSL):
```
sudo apt install -y iverilog verilator gcc-riscv64-unknown-elf python3-venv python3-pip yosys nextpnr-ecp5
python3 -m venv ~/venvs/rvmac && ~/venvs/rvmac/bin/pip install numpy torch torchvision
git submodule update --init tests/riscv-tests      # riscv-tests, pinned; its env submodule is not needed
```
The Makefile uses `PYTHON ?= ~/venvs/rvmac/bin/python` and `CROSS ?= riscv64-unknown-elf-`. Override either on the command line.

| Command | What it does |
|---|---|
| `make test` | Everything below, all self-checking; exits non-zero on any failure |
| `make bench` | Benchmarks all three variants (after re-checking exact match); writes `build/results.md` |
| `make synth` | Yosys + nextpnr-ecp5, with and without the MAC unit; `scripts/report.py` extracts the numbers |
| `make results` | `synth` + `bench`, then copies the tables to `results/` |
| `make model` | Retrains, quantises, evaluates and re-exports the model (downloads MNIST; needs torch) |

`make test` runs these, in order:
- **Lint:** Verilator `-Wall` with zero warnings, for both `HAS_MAC` settings and the synthesis top.
- **Unit tests:** Icarus testbenches for every module: ALU, register file, immediate generator, branch unit, load/store alignment, decoder, RAM, MMIO and MAC.
- **Directed and trap tests:**
  - assembly tests for every instruction;
  - 36 expected-trap tests, each passing only if the CPU halts with the right cause at the right PC (4 more run in the without-MAC build);
  - a randomly generated MAC program checked against a Python model.
- **rv32ui:** 42 of 42 pass. `ma_data` is excluded because misaligned access traps by design.
- **C programs on both simulators:** printing, stack, globals, libgcc multiply/divide, MAC wrappers, and per-variant nn unit tests.
- **Model checks:** reference-model tests, and the 10,000-image accuracy re-checked against `metrics.json`.
- **Inference:** all three variants against the reference, every intermediate value of 100 images (13,900 values per variant).
- **Without-MAC build:** non-MAC tests, MAC instructions trapping, rv32ui, and software inference.

Long programs run on the Verilator harness (`tb/sim_main.cpp`); the two simulators report identical cycle counts.

## Where the numbers come from

| Numbers | Produced by |
|---|---|
| Cycles, dot-product cycles, speed-ups | `sw/infer/bench.c` on Verilator → `scripts/bench.py` → `results/results.md` |
| Exact match, 13,900 values, 98/100 | `ml/check_infer.py` (C output vs `ml/ref_model.py`) |
| Float / int8 accuracy on 10,000 images | `ml/evaluate.py` → `ml/out/metrics.json` |
| Fmax, LUT4, FF, DSP, block RAM | nextpnr-ecp5 `--report` and Yosys `stat -json` → `scripts/report.py` → `results/synth/*.json` |
| Critical path, 50 MHz attempt | nextpnr-ecp5 log (`build/synth/*.nextpnr.log`) |
| Inner-loop listings | `riscv64-unknown-elf-objdump -d` |

## Limitations

- **No board.** The FPGA phase was dropped: there is no UART, no reset synchroniser, no pin constraints and no on-board run. The synthesis numbers are for an ECP5 part with open-source tools and one placer seed. They are not a timing sign-off and don't carry over to other FPGA families or tools.
- **Low Fmax** (about 34.5 MHz). EXEC decodes and executes straight from the block-RAM output in one cycle. Registering the instruction, at the cost of an extra cycle per instruction, would shorten the critical path; this wasn't done.
- **Restricted ISA.** No CSRs, interrupts, privilege modes or M extension. Misaligned accesses trap instead of being emulated, so rv32ui `ma_data` is excluded.
- **Loader-dependent start-up.** `.data` is initialised only by the memory image, not copied at reset, so restarting without reloading the image does not restore initial values.
- **Accumulator not saved.** There is one MAC accumulator and no instruction writes it directly. Code that switches context can read it with `mac.rd`, but restoring it needs `mac.clr` plus accumulating instructions.
- **mac4 input requirements.** It needs 4-byte-aligned arrays and lengths that are a multiple of 4. The exported model guarantees both; `dot_s8` doesn't check them.
- **Limited on-CPU coverage.** Accuracy on 10,000 images comes from the Python reference. Only 100 images run on the simulated CPU, all of them matching exactly.
- **Data-dependent sw timing.** The software-multiply time depends on the data (libgcc `__mulsi3` stops early on zero), so the sw speed-ups are for these images.

## Repository layout

```
rtl/      CPU, decoder, ALU, register file, MAC, RAM, MMIO, SoC top
tb/       Icarus unit testbenches, SoC testbench, Verilator harness
sw/       crt0.S, link.ld, runtime (sw/common), inference (sw/infer), model headers (sw/model),
          directed/trap/nomac assembly tests (sw/tests), C tests (sw/programs/tests)
ml/       training, quantisation, export, integer reference model, evaluation, checks
tests/    riscv-tests submodule and the minimal environment (tests/env/riscv_test.h)
fpga/     synthesis top (no board)
scripts/  elf2hex, test runner, random MAC test generator, synthesis, report and benchmark scripts
results/  generated tables and synthesis summaries (make results)
```
