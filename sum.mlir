// Sum of i/4 for i in [0, n), in 16-bit integers, aimed at the 6502.
//
// Things for the passes to find:
//   - %four is 2 + 2: --canonicalize folds it to a constant.
//   - %ok asks "is i >= 0?". The loop starts at 0 and counts up, so
//     --int-range-optimizations can prove it true, and the select goes away.
//   - The divisor is the constant 4, so no division by zero is possible,
//     and llc turns the divide into a shift.
module attributes {llvm.target_triple = "mos"} {
  func.func @sum_div4(%n: i16) -> i16 {
    %c0 = arith.constant 0 : i16
    %c1 = arith.constant 1 : i16
    %c2 = arith.constant 2 : i16
    %four = arith.addi %c2, %c2 : i16
    %r = scf.for %i = %c0 to %n step %c1 iter_args(%acc = %c0) -> (i16) : i16 {
      %q = arith.divui %i, %four : i16
      %ok = arith.cmpi sge, %i, %c0 : i16
      %q2 = arith.select %ok, %q, %c0 : i16
      %next = arith.addi %acc, %q2 : i16
      scf.yield %next : i16
    }
    return %r : i16
  }
}
