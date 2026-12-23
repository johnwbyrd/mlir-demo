# mlir-demo

A small MLIR program lowered all the way to 6502 machine code with
[llvm-mos](https://github.com/llvm-mos/llvm-mos), plus two checks of how
ClangIR (Clang's MLIR-based code generator) handles the MOS calling
convention.

## Requirements

All paths are absolute and point into a local llvm-mos checkout.

| Tool | Where the scripts look | Used by |
|---|---|---|
| `mlir-opt`, `mlir-translate`, `opt`, `llc` | `~/git/llvm-mos/build-mlir/bin` | `run.sh` |
| `clang`, `clang++` with MOS support | `~/git/llvm-mos/build/bin` | all three scripts |
| llvm-mos SDK install (`mos-sim`, `mos-sim.cfg`) | `~/git/llvm-mos-sdk/build/install` | `cir-abi/self-pointer.sh` |

`build-mlir` was configured from the llvm-mos tree with:

```bash
cmake -S llvm -B build-mlir -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_ENABLE_ASSERTIONS=ON \
  -DLLVM_ENABLE_PROJECTS=mlir \
  -DLLVM_TARGETS_TO_BUILD=X86 \
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD=MOS \
  -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
  -DLLVM_USE_LINKER=lld \
  -DCMAKE_C_COMPILER_LAUNCHER=sccache -DCMAKE_CXX_COMPILER_LAUNCHER=sccache \
  -DLLVM_PARALLEL_LINK_JOBS=4
ninja -C build-mlir mlir-opt mlir-translate opt llc
```

The MLIR tools' location (`BIN` in `run.sh`) is fixed. The clang location
can be overridden with `CLANG=...` for `run.sh` and `cir-abi/check.sh`, and
with `LLVM=...` (a `bin` directory) and `SDK=...` for
`cir-abi/self-pointer.sh`.

## The lowering demo

`sum.mlir` sums `i / 4` for `i` from 0 to `n` in 16-bit integers. It
contains three things for the passes to find: a constant to fold (`2 + 2`),
a check that range analysis can prove (`i >= 0`), and a divide by a
constant that becomes a shift.

```bash
./run.sh
```

Each stage is written to `out/`:

| File | Stage |
|---|---|
| `1-optimized.mlir` | `canonicalize`, `int-range-optimizations`, `canonicalize`; still `scf`/`arith`/`func` |
| `2-cf.mlir` | `convert-scf-to-cf`: the loop becomes blocks, branches and block arguments |
| `3-llvm-dialect.mlir` | everything converted to the `llvm` dialect |
| `4-sum.ll` | `mlir-translate --mlir-to-llvmir`: LLVM IR |
| `5-sum-opt.ll` | `opt -O2`, as `clang -O2` would run it |
| `6-sum-isel.mir` | MOS machine IR after instruction selection |
| `7-sum.s` | 6502 assembly from `llc` |
| `c1-emitc.mlir` | branch from stage 1: converted to the `emitc` dialect |
| `c2-sum.c` | `mlir-translate --mlir-to-cpp`: C source |
| `c3-sum.s` | that C compiled for the 6502 by clang |

The two 6502 outputs, `7-sum.s` (through LLVM IR) and `c3-sum.s` (through
C), have the same loop and differ only in how the code after it is
arranged.

To watch individual passes, run the MLIR stages in one `mlir-opt` call with
`--mlir-print-ir-after-all`, or with
`-debug-only=greedy-rewriter,dialect-conversion` to see each rewrite
pattern (this needs a build with assertions).

## ClangIR ABI checks (`cir-abi/`)

These compare classic Clang code generation with `-fclangir` on the MOS
target. The MOS rules are in llvm-mos's
`clang/lib/CodeGen/Targets/MOS.cpp`: aggregates of at most 32 bits are
passed and returned directly, larger ones indirectly (returned through
`sret`), empty records are ignored, and types with a non-trivial copy
constructor or destructor are meant to go in memory.

### `check.sh`: struct passing

Compiles `abi.cpp` both ways and compares the LLVM IR signatures and calls,
then the 6502 code. It exits nonzero on any difference, and **currently
fails by design**. ClangIR has no MOS ABI lowering and passes every struct
as a first-class value. That matches classic code generation for structs of
up to 32 bits, but not for larger structs (registers instead of a pointer or
`sret`) or empty structs (they take a register). Code built with
`-fclangir` therefore can't safely exchange such structs with classically
compiled code, including the SDK's libraries.

### `self-pointer.sh`: non-trivial copies

`self-pointer.cpp` passes an object that records its own address in its
constructor and copy constructor, and checks whether the callee sees the
same address. The script runs it on the host as a reference and on the
simulated 6502 with both code generators.

```
host:         PASS
mos classic:  FAIL
mos clangir:  FAIL
```

The MOS failure is a bug in classic Clang, not in ClangIR. `MOS.cpp`
sends a record to memory only for `RAA_DirectInMemory`, but the Itanium C++
ABI reports non-trivially-copyable types as `RAA_Indirect`. So they are
passed in registers (`ptr %s.coerce`), and the callee works on a copy at a
new address. Once `MOS.cpp` is fixed, the "mos classic" run should pass.

All scripts write their results to `out/` directories, which git ignores.
