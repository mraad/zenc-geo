// SPDX-License-Identifier: MIT
// Min, max and the orientation test for the overlay hot loops.
// On arm64, fmin/fmax are one instruction (fminnm/fmaxnm). On x86, gcc compiles them to library calls to keep their NaN
// rules, so a plain comparison (one minsd/maxsd) is used. The inputs never hold NaN.
#include <math.h>
#if defined(__aarch64__)
static inline double dmin(double a, double b) { return fmin(a, b); }
static inline double dmax(double a, double b) { return fmax(a, b); }
#else
static inline double dmin(double a, double b) { return a < b ? a : b; }
static inline double dmax(double a, double b) { return a > b ? a : b; }
#endif

// Twice the signed area of a, b, c: > 0 if c is left of a-b. The empty asm statements keep
// the compiler from a fused multiply-add. That rounds only one of the two products, so a
// point equal to a or b would not give 0, and shapes that share a slanted edge would not
// be seen to touch. (A pragma for this works only in clang.)
static inline double orient(double ax, double ay, double bx, double by, double cx, double cy)
{
    double p = (bx - ax) * (cy - ay);
    double q = (by - ay) * (cx - ax);
#if defined(__aarch64__)
    __asm__("" : "+w"(p), "+w"(q));
#elif defined(__FMA__)
    __asm__("" : "+x"(p), "+x"(q));
#endif
    return p - q;
}
