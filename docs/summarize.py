#!/usr/bin/env python3
"""Print the tables of docs/benchmarks.md, section 3, from results.csv: the median of the round medians (ms)
for each operation and implementation, and ratios against rust-geo and rust-geos.
With more than one file, print the ratio tables of section 4: one value for each file.

Usage: python3 docs/summarize.py results.csv
       python3 docs/summarize.py results-m4pro.csv results-xeon48.csv+results-xeon96.csv results-e5.csv results-orin.csv results-spark.csv
"a.csv+b.csv" reads two files as one machine type.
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


def load(path):
    med = defaultdict(list)
    for part in path.split("+"):
        with open(part) as f:
            for row in csv.DictReader(f):
                med[(row["n"], row["impl"], row["op"])].append(float(row["median_ms"]))
    return {k: statistics.median(v) for k, v in med.items()}


def compare(paths):
    runs = [load(p) for p in paths]
    sizes = sorted({k[0] for k in runs[0]}, key=int)
    for a, b in [("zenc-geos", "rust-geos"), ("zenc-native", "rust-geo"), ("zenc-native", "rust-geos")]:
        print(f"\n{a} ÷ {b}\n")
        print("| Operation | " + " | ".join(f"N = {int(n):,}" for n in sizes) + " |")
        print("|---|" + "---|" * len(sizes))
        for op in OPS:
            cells = [" / ".join(f"{t[n, a, op] / t[n, b, op]:.2f}" for t in runs) for n in sizes]
            print(f"| {NAMES.get(op, op)} | " + " | ".join(cells) + " |")


def main(path):
    t = load(path)
    for n in sorted({k[0] for k in t}, key=int):
        print(f"\nN = {int(n):,}: time in ms for one pass\n")
        print("| Operation | " + " | ".join(IMPLS) + " |")
        print("|---|" + "---:|" * len(IMPLS))
        for op in OPS:
            print(f"| {NAMES.get(op, op)} | " + " | ".join(fmt(t.get((n, i, op))) for i in IMPLS) + " |")
        print(f"\nN = {int(n):,}: ratios (below 1× is faster)\n")
        pairs = [("zenc-geos", "rust-geos"), ("zenc-native", "rust-geo"), ("zenc-native", "rust-geos")]
        if not any(k[1].startswith("rust-") for k in t):
            pairs = [("zenc-native", "zenc-geos")]
        print("| Operation | " + " | ".join(f"{a} ÷ {b}" for a, b in pairs) + " |")
        print("|---|" + "---:|" * len(pairs))
        for op in OPS:
            def ratio(a, b):
                x, y = t.get((n, a, op)), t.get((n, b, op))
                return f"{x / y:.2f}×" if x is not None and y else "—"
            print(f"| {NAMES.get(op, op)} | " + " | ".join(ratio(a, b) for a, b in pairs) + " |")


if __name__ == "__main__":
    if len(sys.argv) > 2:
        compare(sys.argv[1:])
    else:
        main(sys.argv[1] if len(sys.argv) > 1 else "results.csv")
