// Does a C++ object with a non-trivial copy constructor keep its address
// when passed by value?
//
// The Itanium C++ ABI says such a type cannot be passed in registers: the
// caller constructs the argument in memory and passes its address, so the
// object the constructor ran on is the object the callee sees. On MOS,
// clang/lib/CodeGen/Targets/MOS.cpp passes it in registers instead (it
// checks only for RAA_DirectInMemory, not RAA_Indirect), so the callee gets
// a copy of the bytes at a new address and the constructor's `this` is
// stale.
//
// Self records its own address. Every check below should print 1.
#include <stdio.h>

struct Self {
  Self *self;                                 // 16 bits: small enough to fit
  Self() : self(this) {}                      // in registers if allowed
  Self(const Self &) : self(this) {}
};

__attribute__((noinline)) int same_address(Self s) { return s.self == &s; }

int main() {
  int fails = 0;

  // C++17 guaranteed elision: the parameter is constructed directly.
  int a = same_address(Self());
  printf("temporary: %d\n", a);
  fails += !a;

  // The copy constructor builds the parameter from an lvalue.
  Self lvalue;
  int b = same_address(lvalue);
  printf("copy:      %d\n", b);
  fails += !b;

  printf("%s\n", fails ? "FAIL" : "PASS");
  return fails;
}
