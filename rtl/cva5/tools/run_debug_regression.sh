#!/bin/bash
#Runs every self-checking debug test, from WSL: bash tools/run_debug_regression.sh
#ONLY=halt_ runs just the tests whose line matches
#Prints one line per test, then the totals. XFAIL tests show known RTL bugs and must fail until those are fixed
cd "$(dirname "$0")/.." || exit 1
export JOBS=3
runs=${DEBUG_RUN_DIR:-$HOME/cva5_debug_runs}
mkdir -p "$runs/logs"; rm -f "$runs"/logs/*
export runs
one() {
    name=$1; kind=$2; from=$3; to=$4; shift 4
    log=$runs/logs/${name}_$from.log
    DEBUG_RUN_DIR=$runs/from_$from bash tools/run_debug_test.sh "$name" "$from" "$to" "$@" > "$log" 2>&1; status=$?
    line=$(tail -1 "$log")
    if [ "$kind" = xfail ]; then
        if [ $status -ne 0 ] && echo "$line" | grep -q ": 0 pass, [1-9]"; then echo "XFAIL $line"; else echo "UNEXPECTED $line"; fi
    elif [ $status -eq 0 ]; then echo "PASS $line"
    else echo "FAIL $line"; fi
}
export -f one
#name kind from to extra arguments
grep -v "^#" tools/debug_regression.txt | grep "${ONLY:-.}" | tr -d '\r' | grep . | xargs -P 3 -L 1 bash -c 'one "$@"' _ | tee "$runs/logs/summary.txt"
awk '{n[$1]++} END {for (k in n) printf "%s %d  ", k, n[k]; print ""}' "$runs/logs/summary.txt"
! grep -q "^FAIL\|^UNEXPECTED" "$runs/logs/summary.txt"
