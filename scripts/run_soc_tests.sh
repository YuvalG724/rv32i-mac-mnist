#!/usr/bin/env bash
# Run program tests on the SoC.
# usage: run_soc_tests.sh <simulator> <test.elf>...
#   <simulator> is either an Icarus image (*.vvp, run with vvp) or the
#   Verilator harness executable. Both take the same plusargs.
# Each <test>.hex must sit next to its ELF.
# If the ELF defines the absolute symbol EXPECT_CAUSE, the test passes only
# if the CPU traps with that cause at the address of trap_here; otherwise it
# must exit with code 0.
# If $EXPECT_DIR/<test>.expected exists, the program's output must match it
# byte for byte.
# Every test is run; the script exits non-zero if any test fails.
set -u
NM=${NM:-riscv64-unknown-elf-nm}
MAX_CYCLES=${MAX_CYCLES:-200000}
EXPECT_DIR=${EXPECT_DIR:-}
sim=$1; shift

case "$sim" in
    *.vvp) run=(vvp -n "$sim"); tag=icarus ;;
    *)     run=("$sim");        tag=verilator ;;
esac

total=0; failed=0; failed_names=""
fail() {  # name, reason
    echo "FAIL $1 [$tag]${2:+: $2}"
    failed=$((failed + 1)); failed_names="$failed_names $1"
}

for elf in "$@"; do
    base=${elf%.elf}
    name=$(basename "$base")
    hex=$base.hex
    log=$base.$tag.log
    out=$base.$tag.out
    total=$((total + 1))
    args=("+hex=$hex" "+max_cycles=$MAX_CYCLES" "+out=$out")
    cause=$($NM "$elf" | awk '$3 == "EXPECT_CAUSE" { print $1 }')
    if [ -n "$cause" ]; then
        pc=$($NM "$elf" | awk '$3 == "trap_here" { print $1 }')
        if [ -z "$pc" ]; then fail "$name" "EXPECT_CAUSE without trap_here"; continue; fi
        args+=("+expect_trap=$((16#$cause))" "+expect_pc=$pc")
    fi
    rm -f "$out"
    if ! "${run[@]}" "${args[@]}" > "$log" 2>&1 || ! tail -n 1 "$log" | grep -q '^PASS'; then
        fail "$name"
        tail -n 5 "$log" | sed 's/^/    /'
        continue
    fi
    expected=${EXPECT_DIR:+$EXPECT_DIR/$name.expected}
    if [ -n "$expected" ] && [ -f "$expected" ]; then
        if ! cmp -s "$expected" "$out"; then
            fail "$name" "output differs from $expected"
            diff "$expected" "$out" | head -n 10 | sed 's/^/    /'
            continue
        fi
        echo "PASS $name [$tag]: $(tail -n 1 "$log" | sed 's/^PASS //'), output matches"
    else
        echo "PASS $name [$tag]: $(tail -n 1 "$log" | sed 's/^PASS //')"
    fi
done
echo "$total tests, $failed failed${failed_names:+:$failed_names}"
[ "$failed" -eq 0 ] && [ "$total" -gt 0 ]
