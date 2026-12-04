# RV32I CPU + int8 MAC accelerator
# Run from WSL/Linux. `make test` runs every test of every completed phase.

CROSS   ?= riscv64-unknown-elf-
CC      := $(CROSS)gcc
NM      := $(CROSS)nm
OBJDUMP := $(CROSS)objdump
PYTHON  ?= $(HOME)/venvs/rvmac/bin/python
PY      ?= python3

ARCH    := -march=rv32i -mabi=ilp32
RAM_SIZE := 65536

IVERILOG := iverilog -g2001 -Wall -Irtl -Itb
VERILATOR := verilator

BUILD   := build
RTL     := $(wildcard rtl/*.v)
RTL_INC := $(wildcard rtl/*.vh)

.PHONY: all test lint test-unit test-isa test-rv32ui test-c clean
all: test

test: lint test-unit test-isa test-rv32ui test-c test-model test-infer test-nomac
	@echo "=== make test: all passed ==="

# ---------------------------------------------------------------- lint
lint:
	@echo "=== lint (verilator -Wall) ==="
	$(VERILATOR) --lint-only -Wall -Irtl --top-module soc $(RTL)
	$(VERILATOR) --lint-only -Wall -Irtl --top-module synth_top -GHAS_MAC=1 $(RTL) fpga/synth_top.v
	$(VERILATOR) --lint-only -Wall -Irtl --top-module synth_top -GHAS_MAC=0 $(RTL) fpga/synth_top.v

# ---------------------------------------------------------------- unit tests
UNIT_TBS := tb_alu tb_regfile tb_immgen tb_branch_unit tb_lsu tb_decoder tb_ram tb_mmio tb_mac
UNIT_VVP := $(addprefix $(BUILD)/unit/,$(addsuffix .vvp,$(UNIT_TBS)))

$(BUILD)/unit/%.vvp: tb/%.v $(RTL) $(RTL_INC) tb/tb_common.vh
	@mkdir -p $(dir $@)
	$(IVERILOG) -s $* -o $@ $< $(RTL)

test-unit: $(UNIT_VVP)
	@echo "=== unit tests ==="
	@set -e; for t in $(UNIT_TBS); do vvp -n $(BUILD)/unit/$$t.vvp; done

# ---------------------------------------------------------------- SoC testbench
$(BUILD)/tb_soc.vvp: tb/tb_soc.v $(RTL) $(RTL_INC)
	@mkdir -p $(dir $@)
	$(IVERILOG) -s tb_soc -o $@ $< $(RTL)

# ---------------------------------------------------------------- directed ISA tests (asm)
ISA_SRC  := $(wildcard sw/tests/isa/*.S)
TRAP_SRC := $(wildcard sw/tests/trap/*.S)
ISA_ELF  := $(patsubst sw/tests/%.S,$(BUILD)/%.elf,$(ISA_SRC) $(TRAP_SRC)) $(BUILD)/gen/mac_random.elf
ASM_FLAGS := $(ARCH) -nostdlib -nostartfiles -Isw/tests -T sw/tests/link.ld -Wl,--build-id=none -Wl,--no-warn-rwx-segments

$(BUILD)/isa/%.elf: sw/tests/isa/%.S sw/tests/test_macros.h sw/tests/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(ASM_FLAGS) -o $@ $<
$(BUILD)/trap/%.elf: sw/tests/trap/%.S sw/tests/test_macros.h sw/tests/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(ASM_FLAGS) -o $@ $<

# Random MAC program, generated with a fixed seed and checked against the
# generator's Python model of the accumulator
$(BUILD)/gen/mac_random.S: scripts/gen_mac_random.py
	@mkdir -p $(dir $@)
	$(PY) scripts/gen_mac_random.py $@ --seed 12345 --blocks 300
$(BUILD)/gen/mac_random.elf: $(BUILD)/gen/mac_random.S sw/tests/test_macros.h sw/tests/link.ld
	$(CC) $(ASM_FLAGS) -o $@ $<

%.hex: %.elf scripts/elf2hex.py
	$(PY) scripts/elf2hex.py $< $@ --size $(RAM_SIZE) --fill 0xdeadbeef

test-isa: $(BUILD)/tb_soc.vvp $(ISA_ELF) $(ISA_ELF:.elf=.hex)
	@echo "=== directed ISA and trap tests ==="
	@NM=$(NM) bash scripts/run_soc_tests.sh $(BUILD)/tb_soc.vvp $(ISA_ELF)

# ---------------------------------------------------------------- riscv-tests rv32ui
# All rv32ui tests found upstream except ma_data: misaligned data access is
# unsupported by design (it traps).
RVT        := tests/riscv-tests
RV32UI_EXCLUDE := ma_data
RV32UI_ALL := $(basename $(notdir $(wildcard $(RVT)/isa/rv32ui/*.S)))
RV32UI     := $(filter-out $(RV32UI_EXCLUDE),$(RV32UI_ALL))
RV32UI_ELF := $(addprefix $(BUILD)/rv32ui/rv32ui-p-,$(addsuffix .elf,$(RV32UI)))
# zifencei only lets the assembler accept the fence.i mnemonic; the CPU
# executes fence.i as a no-op.
RVT_FLAGS  := -march=rv32i_zifencei -mabi=ilp32 -nostdlib -nostartfiles \
              -Itests/env -I$(RVT)/isa/macros/scalar -T tests/env/link.ld \
              -Wl,--build-id=none -Wl,--no-warn-rwx-segments

$(BUILD)/rv32ui/rv32ui-p-%.elf: $(RVT)/isa/rv32ui/%.S tests/env/riscv_test.h tests/env/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(RVT_FLAGS) -o $@ $<

test-rv32ui: $(BUILD)/tb_soc.vvp $(RV32UI_ELF) $(RV32UI_ELF:.elf=.hex)
	@echo "=== riscv-tests rv32ui-p ($(words $(RV32UI)) tests; excluded: $(RV32UI_EXCLUDE)) ==="
	@test -n "$(RV32UI)" || { echo "riscv-tests not found: run git submodule update --init"; exit 1; }
	@NM=$(NM) bash scripts/run_soc_tests.sh $(BUILD)/tb_soc.vvp $(RV32UI_ELF)

# ---------------------------------------------------------------- C programs
# Same flags for every C program (and later every inference variant).
CFLAGS     := $(ARCH) -O2 -ffreestanding -nostdlib -nostartfiles -mstrict-align \
              -Wall -Wextra -Werror -Isw/common
LDFLAGS    := -T sw/link.ld -Wl,--build-id=none -Wl,--no-warn-rwx-segments
COMMON_OBJ := $(BUILD)/sw/crt0.o $(BUILD)/sw/lib.o

$(BUILD)/sw/crt0.o: sw/crt0.S
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c -o $@ $<
# -fno-builtin: keep memset/memcpy loops from being turned into calls to themselves
$(BUILD)/sw/lib.o: sw/common/lib.c sw/common/lib.h sw/common/mmio.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -fno-builtin -c -o $@ $<

C_TESTS    := hello stack globals swmul mac_c nn_unit_sw nn_unit_mac1 nn_unit_mac4
C_TEST_ELF := $(addprefix $(BUILD)/c/,$(addsuffix .elf,$(C_TESTS)))

$(BUILD)/c/%.elf: sw/programs/tests/%.c $(COMMON_OBJ) sw/link.ld sw/common/lib.h sw/common/mmio.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) $(LDFLAGS) -Wl,-Map,$(@:.elf=.map) -o $@ $(COMMON_OBJ) $< -lgcc

# ---------------------------------------------------------------- Verilator harness
VL_DIR := $(BUILD)/verilator
VSOC   := $(VL_DIR)/Vsoc
$(VSOC): tb/sim_main.cpp $(RTL) $(RTL_INC)
	@mkdir -p $(VL_DIR)
	$(VERILATOR) --cc --exe --build -j 0 -O3 -Irtl -DSIM_HEX_PLUSARG --top-module soc \
	    -Mdir $(VL_DIR) -o Vsoc -CFLAGS -O2 tb/sim_main.cpp $(RTL) > $(VL_DIR)/build.log 2>&1 \
	    || { cat $(VL_DIR)/build.log; exit 1; }

test-c: $(BUILD)/tb_soc.vvp $(VSOC) $(C_TEST_ELF) $(C_TEST_ELF:.elf=.hex)
	@echo "=== C programs (rv32i, software multiply via libgcc) ==="
	@# No M-extension instruction may appear in any C program ...
	@for e in $(C_TEST_ELF); do \
	    if $(OBJDUMP) -d $$e | grep -E '\s(mul|mulh|mulhu|mulhsu|div|divu|rem|remu)\s' ; then \
	        echo "FAIL $$e contains M-extension instructions"; exit 1; fi; done
	@# ... and swmul must really go through libgcc
	@for s in __mulsi3 __muldi3 __divsi3 __modsi3 __udivsi3 __umodsi3; do \
	    $(NM) $(BUILD)/c/swmul.elf | grep -q " $$s$$" || { echo "FAIL swmul.elf lacks $$s"; exit 1; }; done
	@echo "check: no M-extension instructions; swmul links libgcc mul/div routines"
	@# Short programs on both simulators; every program on Verilator
	@# (swmul runs ~39M cycles, too long for Icarus).
	@EXPECT_DIR=sw/programs/tests MAX_CYCLES=5000000 NM=$(NM) \
	    bash scripts/run_soc_tests.sh $(BUILD)/tb_soc.vvp $(filter-out %/swmul.elf,$(C_TEST_ELF))
	@EXPECT_DIR=sw/programs/tests MAX_CYCLES=200000000 NM=$(NM) \
	    bash scripts/run_soc_tests.sh $(VSOC) $(C_TEST_ELF)

# ---------------------------------------------------------------- inference (Phase 4+)
# All variants share nn.c and main.c and the same CFLAGS; only the dot
# product (sw/infer/dot_<variant>.c) differs.
INFER_VARIANTS := sw mac1 mac4
INFER_INC := -Isw/infer -Isw/model
INFER_DEPS := sw/infer/nn.h sw/model/model.h sw/model/test_images.h sw/common/lib.h sw/common/mmio.h
INFER_ELF := $(addprefix $(BUILD)/infer/infer_,$(addsuffix .elf,$(INFER_VARIANTS)))

$(BUILD)/infer/%.o: sw/infer/%.c $(INFER_DEPS)
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) $(INFER_INC) -c -o $@ $<

$(BUILD)/infer/infer_%.elf: $(COMMON_OBJ) $(BUILD)/infer/main.o $(BUILD)/infer/nn.o $(BUILD)/infer/dot_%.o sw/link.ld
	$(CC) $(CFLAGS) $(LDFLAGS) -Wl,-Map,$(@:.elf=.map) -o $@ $(filter %.o,$^) -lgcc

# nn_unit_<variant>: requant/argmax/dot unit test, linked with each dot product
$(BUILD)/c/nn_unit_%.elf: sw/programs/tests/nn_unit.c $(COMMON_OBJ) $(BUILD)/infer/nn.o $(BUILD)/infer/dot_%.o sw/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) $(INFER_INC) $(LDFLAGS) -o $@ $(COMMON_OBJ) $(BUILD)/infer/nn.o $(BUILD)/infer/dot_$*.o $< -lgcc

# Disassembly of one function, for the instruction checks below
fn_disasm = $(OBJDUMP) -d $(1) | awk '/^[0-9a-f]+ <$(2)>:/{p=1;next} /^[0-9a-f]+ <.*>:/{p=0} p'

.PHONY: test-infer
test-infer: $(VSOC) $(INFER_ELF) $(INFER_ELF:.elf=.hex)
	@echo "=== C inference vs Python reference (100 images, every intermediate value) ==="
	@for e in $(INFER_ELF); do \
	    if $(OBJDUMP) -d $$e | grep -E '\s(mul|mulh|mulhu|mulhsu|div|divu|rem|remu)\s' ; then \
	        echo "FAIL $$e contains M-extension instructions"; exit 1; fi; done
	@$(call fn_disasm,$(BUILD)/infer/infer_sw.elf,dot_s8) | grep -q '__mulsi3' \
	    || { echo "FAIL infer_sw dot_s8 does not call __mulsi3"; exit 1; }
	@# mac1/mac4 dot products: no software multiply, and the custom-0 encodings
	@# (opcode 0x0b, funct3 011 = mac1 / 001 = mac4) really are there
	@for v in mac1 mac4; do \
	    $(call fn_disasm,$(BUILD)/infer/infer_$$v.elf,dot_s8) > $(BUILD)/infer/dot_$$v.dis; \
	    if grep -q '__mulsi3' $(BUILD)/infer/dot_$$v.dis; then echo "FAIL $$v dot_s8 calls __mulsi3"; exit 1; fi; \
	done
	@# word = funct7|rs2|rs1|funct3|rd|0x0b: hex digit 3 = {rs1[0], funct3}, rd = 0
	@grep -Eq '\s[0-9a-f]{4}[3b]00b\s' $(BUILD)/infer/dot_mac1.dis || { echo "FAIL no mac1 in dot_s8"; exit 1; }
	@grep -Eq '\s[0-9a-f]{4}[19]00b\s' $(BUILD)/infer/dot_mac4.dis || { echo "FAIL no mac4 in dot_s8"; exit 1; }
	@echo "check: sw dot uses __mulsi3; mac1/mac4 dots use the custom instructions and no __mulsi3"
	@MAX_CYCLES=2000000000 NM=$(NM) bash scripts/run_soc_tests.sh $(VSOC) $(INFER_ELF)
	@set -e; for v in $(INFER_VARIANTS); do \
	    cd ml && $(PYTHON) check_infer.py ../$(BUILD)/infer/infer_$$v.verilator.out \
	        --name $$v --json ../$(BUILD)/infer/infer_$$v.json; cd ..; done

# ---------------------------------------------------------------- without-MAC configuration
# The CPU built with HAS_MAC = 0 (the synthesis baseline) is tested too:
# lint, every non-MAC directed test, every trap test, MAC instructions
# trapping, rv32ui, and software inference matching the reference.
NOMAC_SRC := $(wildcard sw/tests/nomac/*.S)
NOMAC_ELF := $(filter-out %/mac.elf %/mac_random.elf,$(ISA_ELF)) \
             $(patsubst sw/tests/%.S,$(BUILD)/%.elf,$(NOMAC_SRC))
VSOC_NOMAC := $(BUILD)/verilator_nomac/Vsoc

$(BUILD)/nomac/%.elf: sw/tests/nomac/%.S sw/tests/test_macros.h sw/tests/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(ASM_FLAGS) -o $@ $<

$(BUILD)/tb_soc_nomac.vvp: tb/tb_soc.v $(RTL) $(RTL_INC)
	@mkdir -p $(dir $@)
	$(IVERILOG) -DNO_MAC -s tb_soc -o $@ $< $(RTL)

$(VSOC_NOMAC): tb/sim_main.cpp $(RTL) $(RTL_INC)
	@mkdir -p $(dir $@)
	$(VERILATOR) --cc --exe --build -j 0 -O3 -Irtl -DSIM_HEX_PLUSARG -GHAS_MAC=0 --top-module soc \
	    -Mdir $(dir $@) -o Vsoc -CFLAGS -O2 tb/sim_main.cpp $(RTL) > $(dir $@)build.log 2>&1 \
	    || { cat $(dir $@)build.log; exit 1; }

.PHONY: test-nomac
test-nomac: $(BUILD)/tb_soc_nomac.vvp $(VSOC_NOMAC) $(NOMAC_ELF) $(NOMAC_ELF:.elf=.hex) \
            $(RV32UI_ELF) $(RV32UI_ELF:.elf=.hex) $(BUILD)/infer/infer_sw.hex
	@echo "=== without-MAC configuration (HAS_MAC = 0) ==="
	$(VERILATOR) --lint-only -Wall -Irtl --top-module soc -GHAS_MAC=0 $(RTL)
	@NM=$(NM) bash scripts/run_soc_tests.sh $(BUILD)/tb_soc_nomac.vvp $(NOMAC_ELF) $(RV32UI_ELF) \
	    > $(BUILD)/nomac_tests.log || { grep -v '^PASS' $(BUILD)/nomac_tests.log; exit 1; }
	@tail -n 1 $(BUILD)/nomac_tests.log
	@mkdir -p $(BUILD)/nomac_infer && cp $(BUILD)/infer/infer_sw.elf $(BUILD)/infer/infer_sw.hex $(BUILD)/nomac_infer/
	@MAX_CYCLES=2000000000 NM=$(NM) bash scripts/run_soc_tests.sh $(VSOC_NOMAC) $(BUILD)/nomac_infer/infer_sw.elf
	cd ml && $(PYTHON) check_infer.py ../$(BUILD)/nomac_infer/infer_sw.verilator.out --name sw_nomac

# ---------------------------------------------------------------- benchmarks (Phase 7)
# `make bench` re-runs the exact-match check for every variant, runs the
# benchmark program of every variant, and writes build/results.md.
BENCH_ELF := $(addprefix $(BUILD)/bench/bench_,$(addsuffix .elf,$(INFER_VARIANTS)))

$(BUILD)/bench/bench_%.elf: $(COMMON_OBJ) $(BUILD)/infer/bench.o $(BUILD)/infer/nn.o $(BUILD)/infer/dot_%.o sw/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $(filter %.o,$^) -lgcc

.PHONY: bench
bench: test-infer $(VSOC) $(BENCH_ELF) $(BENCH_ELF:.elf=.hex)
	@echo "=== benchmarks ==="
	@MAX_CYCLES=2000000000 NM=$(NM) bash scripts/run_soc_tests.sh $(VSOC) $(BENCH_ELF)
	$(PY) scripts/bench.py --build $(BUILD) --variants $(INFER_VARIANTS) --out $(BUILD)/results.md

# ---------------------------------------------------------------- synthesis (no board)
# Yosys + nextpnr-ecp5, with and without the MAC unit. The BRAMs are
# initialised with the mac4 inference program (contents do not affect logic).
.PHONY: synth results
synth: $(BUILD)/infer/infer_mac4.hex
	bash scripts/synth.sh $(BUILD) $(BUILD)/infer/infer_mac4.hex
	$(PY) scripts/report.py $(BUILD)

# Everything for the README: synthesis, then benchmarks; the tables and the
# tool-derived synthesis summaries are copied to results/ (committed).
results: synth bench
	@mkdir -p results/synth
	cp $(BUILD)/results.md $(BUILD)/results.json results/
	cp $(BUILD)/synth/soc_nomac.json $(BUILD)/synth/soc_mac.json results/synth/
	@echo "results written to results/"

# ---------------------------------------------------------------- model (Phase 3)
# `make model` regenerates everything from scratch (downloads MNIST, needs torch).
# The trained/quantised model and the C headers are committed, so
# `make test` only needs NumPy and the MNIST files.
.PHONY: model test-model
model:
	cd ml && $(PYTHON) train.py && $(PYTHON) quantize.py && $(PYTHON) evaluate.py && $(PYTHON) export.py

test-model:
	@echo "=== model: integer reference checks and accuracy on 10,000 test images ==="
	cd ml && $(PYTHON) test_ref_model.py
	cd ml && $(PYTHON) evaluate.py --check

clean:
	rm -rf $(BUILD)

.SECONDARY:
