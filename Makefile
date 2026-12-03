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

.PHONY: all test lint test-unit test-isa clean
all: test

test: lint test-unit test-isa
	@echo "=== make test: all passed ==="

# ---------------------------------------------------------------- lint
lint:
	@echo "=== lint (verilator -Wall) ==="
	$(VERILATOR) --lint-only -Wall -Irtl --top-module soc $(RTL)

# ---------------------------------------------------------------- unit tests
UNIT_TBS := tb_alu tb_regfile tb_immgen tb_branch_unit tb_lsu tb_decoder tb_ram tb_mmio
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
ISA_ELF  := $(patsubst sw/tests/%.S,$(BUILD)/%.elf,$(ISA_SRC) $(TRAP_SRC))
ASM_FLAGS := $(ARCH) -nostdlib -nostartfiles -Isw/tests -T sw/tests/link.ld -Wl,--build-id=none -Wl,--no-warn-rwx-segments

$(BUILD)/isa/%.elf: sw/tests/isa/%.S sw/tests/test_macros.h sw/tests/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(ASM_FLAGS) -o $@ $<
$(BUILD)/trap/%.elf: sw/tests/trap/%.S sw/tests/test_macros.h sw/tests/link.ld
	@mkdir -p $(dir $@)
	$(CC) $(ASM_FLAGS) -o $@ $<

%.hex: %.elf scripts/elf2hex.py
	$(PY) scripts/elf2hex.py $< $@ --size $(RAM_SIZE)

test-isa: $(BUILD)/tb_soc.vvp $(ISA_ELF) $(ISA_ELF:.elf=.hex)
	@echo "=== directed ISA and trap tests ==="
	@NM=$(NM) bash scripts/run_soc_tests.sh $(BUILD)/tb_soc.vvp $(ISA_ELF)

clean:
	rm -rf $(BUILD)

.SECONDARY:
