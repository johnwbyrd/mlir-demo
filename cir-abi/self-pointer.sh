#!/usr/bin/env bash
# Build self-pointer.cpp for the host (the reference) and for the simulated
# 6502 with classic codegen and with ClangIR, and run each.
set -uo pipefail
LLVM=${LLVM:-/home/jbyrd/git/llvm-mos/build/bin}
SDK=${SDK:-/home/jbyrd/git/llvm-mos-sdk/build/install}
DIR=$(cd "$(dirname "$0")" && pwd)
OUT=$DIR/out/self-pointer
rm -rf "$OUT"
mkdir -p "$OUT"
SRC=$DIR/self-pointer.cpp
MOS=("$LLVM/clang++" --config "$SDK/bin/mos-sim.cfg" -std=c++17 -O2)

status=0
run() {
  local name=$1; shift
  echo "=== $name"
  "$@"
  local rc=$?
  echo "(exit $rc)"
  [[ $rc -ne 0 ]] && status=1
}

c++ -std=c++17 -O2 "$SRC" -o "$OUT/host"
run "host" "$OUT/host"

"${MOS[@]}" "$SRC" -o "$OUT/classic.sim"
"${MOS[@]}" -S -emit-llvm -fno-lto "$SRC" -o "$OUT/classic.ll"
run "mos classic" "$SDK/bin/mos-sim" "$OUT/classic.sim"

"${MOS[@]}" -fclangir "$SRC" -o "$OUT/cir.sim"
run "mos clangir" "$SDK/bin/mos-sim" "$OUT/cir.sim"

echo "=== same_address signature (classic)"
grep -E '^define .*same_address' "$OUT/classic.ll"
exit $status
