#!/usr/bin/env python3
"""Print README tables from results.csv: the median of the round medians (ms)
for each operation and implementation, and ratios against rust-geo and rust-geos.

Usage: python3 docs/summarize.py results.csv
"""
import csv
import statistics
import sys
from collections import defaultdict

IMPLS = ["rust-geo", "rust-geos", "zenc-geos", "zenc-native"]
OPS = ["load", "area", "centroid", "hull", "pip", "intersection", "buffer"]
NAMES = {"load": "load (WKB)", "hull": "convex hull", "pip": "point in polygon", "buffer": "buffer 0.1"}


def fmt(v):
    if v is None:
        return "—"
    return f"{v:.3g}" if v < 100 else f"{v:.0f}"


def main(path):
    med = defaultdict(list)
    with open(path) as f:
        for row in csv.DictReader(f):
            med[(row["n"], row["impl"], row["op"])].append(float(row["median_ms"]))
    t = {k: statistics.median(v) for k, v in med.items()}
    for n in sorted({k[0] for k in t}, key=int):
        print(f"\nN = {int(n):,}: time in ms for one pass\n")
        print("| Operation | " + " | ".join(IMPLS) + " |")
        print("|---|" + "---:|" * len(IMPLS))
        for op in OPS:
            print(f"| {NAMES.get(op, op)} | " + " | ".join(fmt(t.get((n, i, op))) for i in IMPLS) + " |")
        print(f"\nN = {int(n):,}: ratios (below 1× is faster)\n")
        print("| Operation | zenc-geos ÷ rust-geos | zenc-native ÷ rust-geo | zenc-native ÷ rust-geos |")
        print("|---|---:|---:|---:|")
        for op in OPS:
            def ratio(a, b):
                x, y = t.get((n, a, op)), t.get((n, b, op))
                return f"{x / y:.2f}×" if x is not None and y else "—"
            print(f"| {NAMES.get(op, op)} | {ratio('zenc-geos', 'rust-geos')} | "
                  f"{ratio('zenc-native', 'rust-geo')} | {ratio('zenc-native', 'rust-geos')} |")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "results.csv")
