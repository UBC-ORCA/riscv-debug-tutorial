#!/bin/bash
#Runs self-checking debug tests from test_benches/verilator/debug
#Usage, from WSL: tools/run_debug_test.sh TEST [PARAM_FROM PARAM_TO] [-- extra simulator arguments]
#The program reads PARAM at 0x60000020, each value is one run
#Failing runs keep their folder with wave.fst, passing runs keep only sim.out
root=$(cd "$(dirname "$0")/.." && pwd)
sim=${CVA5_DEBUG_SIM:-$HOME/cva5_debug_sim/cva5-debug-sim}
runs=${DEBUG_RUN_DIR:-$HOME/cva5_debug_runs}
test=$1; shift
from=0; to=0
if [ -n "$1" ] && [ "$1" != "--" ]; then from=$1; to=$2; shift 2; fi
[ "$1" = "--" ] && shift
out=$runs/$test; rm -rf "$out"; mkdir -p "$out"
riscv64-unknown-elf-gcc -march=rv32im_zicsr_zifencei -mabi=ilp32 -nostdlib -nostartfiles -Wl,-Ttext=0x80000000 -o "$out/$test.elf" "$root/test_benches/verilator/debug/$test.S" || exit 1
riscv64-unknown-elf-nm "$out/$test.elf" | grep -q "^80001000 . debug_rom_halt" || { echo "FAIL $test: debug_rom_halt is not at 80001000"; exit 1; }
riscv64-unknown-elf-nm "$out/$test.elf" | grep -q "^80001008 . debug_rom_exception" || { echo "FAIL $test: debug_rom_exception is not at 80001008"; exit 1; }
riscv64-unknown-elf-objcopy -O binary "$out/$test.elf" "$out/$test.bin"
printf '%s' "$(od -An -tx4 -v -w4 "$out/$test.bin" | tr -d ' ')" > "$out/$test.hex"
run_one() {
    p=$1; shift
    dir=$out/param_$p; mkdir -p "$dir"; cd "$dir" || exit 1
    timeout 60 "$sim" run.log "$out/$test.hex" wave.fst pc.log +selfcheck +param="$p" "$@" > sim.out 2>&1; status=$?
    if [ $status -eq 0 ] && ! grep -q "Error\|FAILED" sim.out && grep -q "DEBUG: terminated" sim.out; then
        touch pass; rm -f wave.fst run.log
    else
        echo "FAIL $test param $p, exit $status: $(grep -m 2 "Error\|FAILED\|Stall" sim.out | tr '\n' ' ') see $dir"
    fi
}
export -f run_one; export out test sim
seq "$from" "$to" | xargs -P "${JOBS:-3}" -I{} bash -c 'run_one "$@"' _ {} "$@" > "$out/failures.txt"
head -10 "$out/failures.txt"
pass=$(ls "$out"/param_*/pass 2>/dev/null | wc -l); fail=$((to - from + 1 - pass))
grep -h "^COVER" "$out"/param_*/sim.out | awk '{print $2}' | sort | uniq -c
echo "$test: $pass pass, $fail fail"
[ $fail -eq 0 ]
