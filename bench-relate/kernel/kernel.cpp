// See kernel.zc.
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static inline int ray_step(double qx, double qy, double ax, double ay, double bx, double by) {
    if (ax < qx && bx < qx) { return 0; }
    if (qx == bx && qy == by) { return -1; }
    if (ay == qy && by == qy) {
        double lo = ax > bx ? bx : ax;
        double hi = ax > bx ? ax : bx;
        return qx >= lo && qx <= hi ? -1 : 0;
    }
    if ((ay > qy && by <= qy) || (by > qy && ay <= qy)) {
        double l = (ax - qx) * (by - qy);
        double r = (ay - qy) * (bx - qx);
        double det = l - r;
        if (fabs(det) < fabs(l + r) * 3.3306690621773724e-16) { return -1; }
        int s = det > 0.0 ? 1 : (det < 0.0 ? -1 : 0);
        if (s == 0) { return -1; }
        if (by < ay) { s = -s; }
        return s > 0 ? 1 : 0;
    }
    return 0;
}

__attribute__((noinline))
static int inside(double qx, double qy, const double* xs, const double* ys, size_t n) {
    int odd = 0;
    for (size_t i = 1; i < n; i++) {
        int s = ray_step(qx, qy, xs[i - 1], ys[i - 1], xs[i], ys[i]);
        if (s < 0) { return 2; }
        odd = odd ^ s;
    }
    return odd;
}

static double rnd(uint64_t* seed) {
    *seed = *seed * 6364136223846793005ull + 1442695040888963407ull;
    return (double)(*seed >> 33) / 2147483648.0;
}

int main() {
    size_t n = 10001;
    double* xs = (double*)malloc(n * sizeof(double));
    double* ys = (double*)malloc(n * sizeof(double));
    uint64_t seed = 1;
    for (size_t i = 0; i < n - 1; i++) {
        double a = 2.0 * M_PI * (double)i / (double)(n - 1);
        double r = 0.6 + 0.4 * rnd(&seed);
        xs[i] = r * cos(a);
        ys[i] = r * sin(a);
    }
    xs[n - 1] = xs[0];
    ys[n - 1] = ys[0];
    double best = 1e300;
    int64_t sum = 0;
    for (int pass = 0; pass < 20; pass++) {
        timespec t0, t1;
        clock_gettime(CLOCK_MONOTONIC, &t0);
        sum = 0;
        seed = 2;
        for (int k = 0; k < 2000; k++) {
            double x = 2.0 * rnd(&seed) - 1.0;
            double y = 2.0 * rnd(&seed) - 1.0;
            sum += inside(x, y, xs, ys, n);
        }
        clock_gettime(CLOCK_MONOTONIC, &t1);
        double ms = (double)(t1.tv_sec - t0.tv_sec) * 1e3 + (double)(t1.tv_nsec - t0.tv_nsec) / 1e6;
        if (ms < best) { best = ms; }
    }
    printf("%.3f,%lld\n", best, (long long)sum);
}
