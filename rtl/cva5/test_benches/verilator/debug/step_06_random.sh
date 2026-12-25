#!/bin/bash
#DBG-STEP-06: step through whole random programs, usage from WSL: step_06_random.sh SEED_FROM SEED_TO [LENGTH]
#The ROM of a program from gen_random_debug_test.py is swapped for one that sets dcsr.step to PARAM
#param 1 steps every instruction, param 0 only halts once
#Both runs must retire the same program PCs and end with the same registers
#The stepped run must enter the ROM exactly once per retired program instruction
here=$(cd "$(dirname "$0")" && pwd); root=$here/../../..
runs=${DEBUG_RUN_DIR:-$HOME/cva5_debug_runs}; bad=0
for seed in $(seq "$1" "$2"); do
    t=step_06_random_$seed
    python3 "$root/tools/gen_random_debug_test.py" --seed "$seed" --length "${3:-300}" --out "$here/$t.S" || exit 1
    python3 - "$here/$t.S" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace("_start:\n", "_start:\n    li   x1, 0x60000010\n    sw   x0, 0(x1)\n", 1)
rom = """halt_handler:
    csrw 0x7b2, x5
    li   x5, 0x60000020
    lw   x5, 0(x5)
    slli x5, x5, 2
    csrs 0x7b0, x5
    csrr x5, 0x7b2
    dret
"""
assert "halt_handler:\n    dret\n" in s
s = s.replace("halt_handler:\n    dret\n", rom, 1)
open(p, "w", newline="\n").write(s)
PY
    bash "$root/tools/run_debug_test.sh" "$t" 0 1 -- +regs_out=regs.txt > "/tmp/$t.out" 2>&1 || { echo "FAIL seed $seed: $(grep FAIL "/tmp/$t.out" | head -2)"; bad=1; continue; }
    python3 - "$runs/$t" "$seed" <<'PY' || bad=1
import sys
d, seed = sys.argv[1:]
def split(n):
    pcs = [int(x, 16) for x in open(f"{d}/param_{n}/pc.log") if x.strip()]
    prog = [p for p in pcs if not 0x80001000 <= p < 0x80002000]
    return prog, pcs, open(f"{d}/param_{n}/regs.txt").read()
ref, step = split(0), split(1)
#Program instructions retired between two ROM entries must be exactly 1
gaps, run, entries = {}, 0, 0
for p in step[1]:
    if p == 0x80001000:
        if entries: gaps[run] = gaps.get(run, 0) + 1
        entries += 1; run = 0
    elif not 0x80001000 <= p < 0x80002000:
        run += 1
#The two runs stop at slightly different points of the final self-loop
n = min(len(ref[0]), len(step[0]))
ok = ref[0][:n] == step[0][:n] and ref[2] == step[2] and set(gaps) == {1} and entries > 100 and n > 100 and abs(len(ref[0]) - len(step[0])) <= 3
print("PASS" if ok else "FAIL", f"seed {seed}: {entries} entries, {len(step[0])} stepped and {len(ref[0])} reference instructions, gaps {gaps}, regs match {ref[2] == step[2]}")
sys.exit(not ok)
PY
done
exit $bad
