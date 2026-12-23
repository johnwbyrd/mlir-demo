#!/usr/bin/env bash
# Lower sum.mlir step by step to 6502 assembly, saving each stage.
set -euo pipefail
BIN=/home/jbyrd/git/llvm-mos/build-mlir/bin
# build-mlir has no clang; use the one from the main build unless overridden.
CLANG=${CLANG:-/home/jbyrd/git/llvm-mos/build/bin/clang}
DIR=$(cd "$(dirname "$0")" && pwd)
OUT=$DIR/out
rm -rf "$OUT"
mkdir -p "$OUT"

# 1. High-level cleanup and range analysis, still in scf/arith/func.
"$BIN/mlir-opt" "$DIR/sum.mlir" \
  --canonicalize --int-range-optimizations --canonicalize \
  -o "$OUT/1-optimized.mlir"

# C branch: the optimized MLIR -> the emitc dialect -> C source.
# form-expressions folds single-use temporaries into C expressions. The
# conversion adds no #include, so stdint.h is prepended for int16_t.
"$BIN/mlir-opt" "$OUT/1-optimized.mlir" \
  --convert-scf-to-emitc --convert-arith-to-emitc --convert-func-to-emitc \
  --form-expressions \
  -o "$OUT/c1-emitc.mlir"
{ printf '#include <stdint.h>\n\n'
  "$BIN/mlir-translate" --mlir-to-cpp "$OUT/c1-emitc.mlir"; } > "$OUT/c2-sum.c"
# Compile the generated C for the 6502. -ffreestanding uses clang's own
# stdint.h instead of the host's.
"$CLANG" --target=mos -mcpu=mos6502 -ffreestanding -O2 -S \
  "$OUT/c2-sum.c" -o "$OUT/c3-sum.s"

# 2. Structured loop -> blocks and branches (cf dialect, block arguments).
"$BIN/mlir-opt" "$OUT/1-optimized.mlir" --convert-scf-to-cf \
  -o "$OUT/2-cf.mlir"

# 3. Everything -> the llvm dialect.
"$BIN/mlir-opt" "$OUT/2-cf.mlir" \
  --convert-arith-to-llvm --convert-cf-to-llvm --convert-func-to-llvm \
  --reconcile-unrealized-casts \
  -o "$OUT/3-llvm-dialect.mlir"

# 4. llvm dialect -> real LLVM IR.
"$BIN/mlir-translate" --mlir-to-llvmir "$OUT/3-llvm-dialect.mlir" \
  -o "$OUT/4-sum.ll"

# 5. LLVM's middle-end optimizer, as clang -O2 would run it.
"$BIN/opt" -mtriple=mos -mcpu=mos6502 -O2 -S "$OUT/4-sum.ll" \
  -o "$OUT/5-sum-opt.ll"

# 6. Optimized LLVM IR -> MOS machine IR after instruction selection.
"$BIN/llc" -mtriple=mos -mcpu=mos6502 -O2 -stop-after=finalize-isel \
  "$OUT/5-sum-opt.ll" -o "$OUT/6-sum-isel.mir"

# 7. Optimized LLVM IR -> 6502 assembly.
"$BIN/llc" -mtriple=mos -mcpu=mos6502 -O2 "$OUT/5-sum-opt.ll" \
  -o "$OUT/7-sum.s"

ls -l "$OUT"
