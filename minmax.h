// SPDX-License-Identifier: MIT
// Min and max for the overlay hot loops. On arm64, fmin/fmax are one instruction
// (fminnm/fmaxnm). On x86, gcc compiles them to library calls to keep their NaN
// rules, so a plain comparison (one minsd/maxsd) is used. The inputs never hold NaN.
#include <math.h>
#if defined(__aarch64__)
static inline double dmin(double a, double b) { return fmin(a, b); }
static inline double dmax(double a, double b) { return fmax(a, b); }
#else
static inline double dmin(double a, double b) { return a < b ? a : b; }
static inline double dmax(double a, double b) { return a > b ? a : b; }
#endif
