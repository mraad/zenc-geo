"""Prints the tables of docs/benchmarks.md, section 5.13, from the files of bench-batch.sh.

    python3 docs/batch_table.py results-batch-xeon192.csv
"""
import csv
import statistics
import sys

for path in sys.argv[1:]:
    times = {}  # (operation, vertices, pairs) -> (implementation, threads) -> ms
    with open(path) as f:
        for r in csv.DictReader(f):
            key = r["op"], int(r["vertices"]), int(r["pairs"])
            times.setdefault(key, {}).setdefault((r["impl"], int(r["threads"])), []).append(float(r["median_ms"]))
    cols = list(dict.fromkeys(c for t in times.values() for c in t))
    impls = list(dict.fromkeys(i for i, _ in cols))
    threads = sorted({t for _, t in cols})
    print(f"{path}: ms, median of the rounds\n")
    print("| Operation | Vertices | Pairs | Program | " + " | ".join(f"{t} thr." for t in threads) + " | Best gain |")
    print("|---|--:|--:|---|" + "--:|" * (len(threads) + 1))
    for (op, v, n), t in times.items():
        for i in impls:
            ms = [statistics.median(t[i, k]) for k in threads]
            cells = " | ".join(f"{x:,.1f}" if x < 100 else f"{x:,.0f}" for x in ms)
            print(f"| {op} | {v:,} | {n:,} | {i} | {cells} | ×{ms[0] / min(ms):.0f} |")
    print()
