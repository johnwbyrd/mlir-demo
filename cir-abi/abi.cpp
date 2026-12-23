// Struct-passing cases for comparing ClangIR (-fclangir) with classic Clang
// codegen on MOS. The rules under test are in
// clang/lib/CodeGen/Targets/MOS.cpp:
//   - aggregates of at most 32 bits are passed and returned directly;
//   - larger ones, and ones with a non-trivial copy constructor or
//     destructor, are passed indirectly (not byval) and returned via sret;
//   - empty records are ignored.
// int is 16 bits on MOS, long is 32.

extern "C" {

struct S8 { char a; };                  //  8 bits: direct
struct S16 { char a, b; };              // 16 bits: direct
struct S24 { char a, b, c; };           // 24 bits: direct, odd size
struct S32 { int a, b; };               // 32 bits: direct, the limit
struct SF { float f; };                 // 32 bits of float: direct
struct S40 { char a[5]; };              // 40 bits: indirect
struct S64 { long a, b; };              // 64 bits: indirect
struct Empty {};                        // ignored

// Callee side: how each struct arrives.
char take8(S8 s) { return s.a; }
char take16(S16 s) { return s.a + s.b; }
char take24(S24 s) { return s.a + s.b + s.c; }
int take32(S32 s) { return s.a + s.b; }
float takeF(SF s) { return s.f; }
char take40(S40 s) { return s.a[0] + s.a[4]; }
long take64(S64 s) { return s.a + s.b; }
int takeEmpty(Empty, int x) { return x; }

// A struct after a scalar, to see where the registers go.
int mixed(char c, S16 s, int x) { return c + s.a + s.b + x; }

// Return side.
S8 ret8(char a) { return {a}; }
S16 ret16(char a, char b) { return {a, b}; }
S24 ret24(char a) { return {a, a, a}; }
S32 ret32(int a, int b) { return {a, b}; }
S40 ret40(char a) { return {{a, a, a, a, a}}; }
S64 ret64(long a) { return {a, a}; }
Empty retEmpty() { return {}; }

// Caller side: how each struct is passed to and received from a function
// defined elsewhere.
char ext8(S8);
char ext24(S24);
int ext32(S32);
char ext40(S40);
long ext64(S64);
S24 extRet24();
S40 extRet40();

long callAll(S8 a, S24 b, S32 c, S40 *d, S64 *e) {
  return ext8(a) + ext24(b) + ext32(c) + ext40(*d) + ext64(*e) +
         extRet24().a + extRet40().a[4];
}

} // extern "C"

// C++ only: a 1-byte struct with a non-trivial copy constructor must go in
// memory even though it is small.
struct NT {
  char a;
  NT(char x) : a(x) {}
  NT(const NT &o);
};
char takeNT(NT s) { return s.a; }
char extNT(NT);
char callNT(char x) { return extNT(NT(x)); }
