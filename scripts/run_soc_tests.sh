#!/usr/bin/env bash
# Run program tests on the Icarus SoC testbench.
# usage: run_soc_tests.sh <tb_soc.vvp> <test.elf>...
# Each <test>.hex must sit next to its ELF. If the ELF defines the absolute
# symbol EXPECT_CAUSE, the test passes only if the CPU traps with that cause
# at the address of the symbol trap_here; otherwise it must exit with code 0.
# Every test is run; the script exits non-zero if any test fails.
set -u
NM=${NM:-riscv64-unknown-elf-nm}
MAX_CYCLES=${MAX_CYCLES:-200000}
vvp_file=$1; shift

total=0; failed=0; failed_names=""
for elf in "$@"; do
    base=${elf%.elf}
    name=$(basename "$base")
    hex=$base.hex
    log=$base.log
    args=("+hex=$hex" "+max_cycles=$MAX_CYCLES")
    cause=$($NM "$elf" | awk '$3 == "EXPECT_CAUSE" { print $1 }')
    if [ -n "$cause" ]; then
        pc=$($NM "$elf" | awk '$3 == "trap_here" { print $1 }')
        if [ -z "$pc" ]; then
            echo "FAIL $name (EXPECT_CAUSE without trap_here)"
            failed=$((failed + 1)); failed_names="$failed_names $name"; total=$((total + 1))
            continue
        fi
        args+=("+expect_trap=$((16#$cause))" "+expect_pc=$pc")
    fi
    total=$((total + 1))
    if vvp -n "$vvp_file" "${args[@]}" > "$log" 2>&1 && tail -n 1 "$log" | grep -q '^PASS'; then
        echo "PASS $name: $(tail -n 1 "$log" | sed 's/^PASS //')"
    else
        echo "FAIL $name"
        tail -n 5 "$log" | sed 's/^/    /'
        failed=$((failed + 1)); failed_names="$failed_names $name"
    fi
done
echo "$total tests, $failed failed${failed_names:+:$failed_names}"
[ "$failed" -eq 0 ] && [ "$total" -gt 0 ]
