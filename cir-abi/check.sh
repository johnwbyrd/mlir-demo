#!/usr/bin/env bash
# Compile abi.cpp for MOS with classic Clang codegen and with ClangIR, and
# compare the function signatures, the calls, and the 6502 code.
# Exits nonzero if anything differs.
set -uo pipefail
CLANG=${CLANG:-/home/jbyrd/git/llvm-mos/build/bin/clang}
DIR=$(cd "$(dirname "$0")" && pwd)
OUT=$DIR/out
rm -rf "$OUT"
mkdir -p "$OUT"
FLAGS=(--target=mos -mcpu=mos6502 -ffreestanding -O2)

status=0
for mode in classic cir; do
  extra=()
  [[ $mode == cir ]] && extra=(-fclangir)
  if ! "$CLANG" "${FLAGS[@]}" "${extra[@]}" -S -emit-llvm "$DIR/abi.cpp" \
         -o "$OUT/$mode.ll" 2> "$OUT/$mode-ll.err"; then
    echo "$mode: LLVM IR compile failed:"; cat "$OUT/$mode-ll.err"; status=1
  fi
  if ! "$CLANG" "${FLAGS[@]}" "${extra[@]}" -S "$DIR/abi.cpp" \
         -o "$OUT/$mode.s" 2> "$OUT/$mode-s.err"; then
    echo "$mode: assembly compile failed:"; cat "$OUT/$mode-s.err"; status=1
  fi
  # The ABI is in the define/declare lines and the calls. Drop attribute
  # group references (#0) and metadata, which differ for unrelated reasons.
  grep -E '^(define|declare)|= (tail )?call|^  (tail )?call' "$OUT/$mode.ll" \
    | sed -E 's/ #[0-9]+//g; s/, !.*$//; s/ (local_unnamed_addr|dso_local|comdat)//g' \
    | sort > "$OUT/$mode.sig"
  # Instructions only, without comments, labels' comments or directives.
  grep -vE '^\s*(;|\.)' "$OUT/$mode.s" | sed -E 's/\s*;.*$//' \
    > "$OUT/$mode.asm"
done

echo "=== Signatures and calls (classic < > cir)"
if diff "$OUT/classic.sig" "$OUT/cir.sig"; then echo "identical"; else status=1; fi
echo "=== 6502 code (classic < > cir)"
if diff "$OUT/classic.asm" "$OUT/cir.asm" > "$OUT/asm.diff"; then
  echo "identical"
else
  echo "$(grep -c '^[<>]' "$OUT/asm.diff") lines differ; see $OUT/asm.diff"
  status=1
fi
exit $status
