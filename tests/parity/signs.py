#!/usr/bin/env python3
"""Checks the exact signs of relate/exact.zc with fractions.

    signs.py PROGRAM [N] [SEED]      PROGRAM is the build of exact.zc; `PROGRAM signs` reads 8 points for each case
"""
import random
import struct
import subprocess
import sys
from fractions import Fraction

program, n, seed = sys.argv[1], int((sys.argv[2:] or [20000])[0]), int((sys.argv[3:] or [1])[0])
rng = random.Random(seed)


def sign(v):
    return (v > 0) - (v < 0)


def cross(a, b, c, d):
    return (b[0] - a[0]) * (d[1] - c[1]) - (b[1] - a[1]) * (d[0] - c[0])


def crossing(a, b, c, d):
    """The crossing of the segments in their interiors, or None."""
    if cross(a, b, a, c) * cross(a, b, a, d) >= 0 or cross(c, d, c, a) * cross(c, d, c, b) >= 0:
        return None
    t = cross(a, c, c, d) / cross(a, b, c, d)
    return a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])


def number(kind, scale):
    small = rng.randint(-6, 6)
    if kind == 0:
        return small * scale
    if kind == 1:
        return small * scale * (1 + rng.randint(-3, 3) * 2.0**-52)
    if kind == 2:
        return small * 2.0 ** rng.choice((scale and 0, -1074, -1000, -500, 0, 500, 1000))
    return small / rng.choice((3, 7, 21)) + scale


cases = []
for _ in range(n):
    kind, scale = rng.randrange(4), rng.choice((1.0, 0.1, 5e5, 2.0**-1060, 2.0**1000, 1e-170, 1e155))
    p = [(number(kind, scale), number(kind, scale)) for _ in range(8)]
    # Segments that are almost parallel: each has its ends on both sides of the other one, a few units in the last place away.
    if rng.random() < 0.4:
        (ax, ay), (bx, by) = p[0], p[1]
        for i, t in ((2, rng.uniform(-0.2, 0.4)), (3, rng.uniform(0.6, 1.2))):
            p[i] = ax + t * (bx - ax), ay + t * (by - ay)
            if ay != by:
                p[i] = p[i][0], p[i][1] * (1 + rng.choice((-8, -2, -1, 0, 1, 2, 8, 1000, -1000)) * 2.0**-52)
    # Often the two crossings share a segment, so they are near each other or equal.
    if rng.random() < 0.5:
        p[4:6] = p[0:2]
    if rng.random() < 0.3:
        p[4:8] = p[0], p[1], p[2], (p[3][0], p[3][1] * (1 + rng.choice((-1, 1)) * 2.0**-52))
    if rng.random() < 0.2:
        p[4:8] = p[2], p[3], p[0], p[1]
    cases.append(p)
data = b"".join(struct.pack("<16d", *(v for q in p for v in q)) for p in cases)
out = subprocess.run([program, "signs"], input=data, capture_output=True, check=True).stdout
wrong = crossed = 0
for p, got in zip(cases, struct.iter_unpack("<10i", out), strict=True):
    q = [(Fraction(x), Fraction(y)) for x, y in p]
    s, t = crossing(*q[:4]), crossing(*q[4:])
    want = [sign(cross(q[0], q[1], q[0], q[2]))] * 2 + [sign(cross(*q[:4]))] * 2
    if s is None or t is None:
        want += [0] * 6
    else:
        crossed += 1
        side = sign(cross(q[4], q[5], q[4], s))
        order = (s > t) - (s < t)
        want += [order, order, side, side, sign(s[0] - q[4][0]), sign(s[1] - q[4][1])]
    if want != list(got):
        wrong += 1
        if wrong < 6:
            print(p, "ours", got, "exact", want)
print(f"signs: {n} cases, {crossed} with two crossings, {wrong} wrong")
sys.exit(wrong > 0 or crossed == 0)
