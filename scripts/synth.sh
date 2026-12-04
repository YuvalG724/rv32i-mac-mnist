#!/usr/bin/env bash
# Board-independent synthesis + place-and-route for a Lattice ECP5 part with
# Yosys and nextpnr-ecp5, with and without the MAC unit.
#
# usage: synth.sh <build_dir> <init_hex>
#   <init_hex>  RAM image the BRAMs are initialised with (any program; it
#               does not change the logic, only the BRAM contents)
#
# Settings (environment):
#   ECP5_DEVICE   nextpnr device flag      (default: 25k  -> LFE5U-25F)
#   ECP5_PACKAGE  package                  (default: CABGA381)
#   ECP5_SPEED    speed grade              (default: 6)
#   TARGET_MHZ    clock constraint for P&R (default: 30; a first run at
#                 50 MHz achieved about 34.5 MHz for both configurations,
#                 limited by the CPU's EXEC path, not by the MAC unit)
#   SEED          nextpnr placer seed      (default: 1)
# Outputs per configuration in <build_dir>/synth/:
#   <cfg>.yosys.log, <cfg>.stat.json, <cfg>.nextpnr.log, <cfg>.report.json
set -euo pipefail
build=$1
init_hex=$2
dev=${ECP5_DEVICE:-25k}
pkg=${ECP5_PACKAGE:-CABGA381}
speed=${ECP5_SPEED:-6}
mhz=${TARGET_MHZ:-30}
seed=${SEED:-1}
out=$build/synth
mkdir -p "$out"

for cfg in soc_nomac soc_mac; do
    has_mac=$([ "$cfg" = soc_mac ] && echo 1 || echo 0)
    echo "=== $cfg (HAS_MAC=$has_mac): yosys synth_ecp5"
    yosys -q -l "$out/$cfg.yosys.log" -p "
        read_verilog -Irtl rtl/alu.v rtl/branch_unit.v rtl/cpu.v rtl/decoder.v rtl/immgen.v
        read_verilog -Irtl rtl/lsu_load.v rtl/lsu_store.v rtl/mac.v rtl/mmio.v rtl/ram.v
        read_verilog -Irtl rtl/regfile.v rtl/soc.v fpga/synth_top.v
        chparam -set HAS_MAC $has_mac -set INIT_FILE \"$init_hex\" synth_top
        synth_ecp5 -top synth_top -json $out/$cfg.json
        tee -o $out/$cfg.stat.json stat -json
    "
    echo "=== $cfg: nextpnr-ecp5 --$dev --package $pkg --speed $speed --freq $mhz"
    nextpnr-ecp5 --"$dev" --package "$pkg" --speed "$speed" --freq "$mhz" --seed "$seed" \
        --json "$out/$cfg.json" --report "$out/$cfg.report.json" \
        --timing-allow-fail --log "$out/$cfg.nextpnr.log" -q
    echo "$dev $pkg $speed $mhz $seed" > "$out/$cfg.settings"
done
