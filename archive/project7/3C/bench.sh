#!/usr/bin/env bash
set -euo pipefail

# Run from project5 root
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

# These correspond to:
# tests/asm/benchmarks/{bubblesort_large,hash_lookup,image_filter,matmul_4x4}.asm
PROGRAMS=(bubblesort_large hash_lookup image_filter matmul_4x4)
#PROGRAMS=(25sort)
LOG_DIR="$ROOT_DIR/logs_asm/4-way32-byte"
mkdir -p "$LOG_DIR"

for p in "${PROGRAMS[@]}"; do
  echo "=============================="
  echo "Running PROGRAM=$p"
  echo "=============================="

  # 1) Build program.mem via the provided Makefile
  ( cd tests/asm && make PROGRAM="$p" )

  # 2) Build and run simulation
  iverilog -g2012 -o sim.out rtl/*.v tb/tb.v

  # Save sim output per test
  vvp sim.out |& tee "$LOG_DIR/${p}.log"

  echo "Done: $p (log: $LOG_DIR/${p}.log)"
  echo
done

echo "All done."
