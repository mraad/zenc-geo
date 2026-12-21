"""Prints the tables of docs/benchmarks.md, section 5.12, from the files of bench-relate.sh.

    python3 docs/relate_table.py results-relate-m4pro.csv results-relate-xeon48.csv results-relate-e5.csv results-relate-orin.csv results-relate-spark.csv
"a.csv+b.csv" reads two files as one machine type.
"""
import csv
import statistics
import sys

times = {}  # (workload, operation, vertices) -> implementation -> machine -> medians in us
for path in sys.argv[1:]:
    for part in path.split("+"):
        with open(part) as f:
            for r in csv.DictReader(f):
                key = r["workload"], r["op"], int(r["vertices"])
                us = float(r["median_ms"]) * 1000 / int(r["calls"])
                times.setdefault(key, {}).setdefault(r["impl"], {}).setdefault(path, []).append(us)

names = list(dict.fromkeys(k[:2] for k in times))
sizes = sorted({k[2] for k in times})
for other, title in (("geos", "GEOS 3.15.1"), ("geo", "Rust `geo` 0.33")):
    print(f"Zen C time ÷ {title} time:\n")
    print("| Workload | Operation | " + " | ".join(f"{v:,} vertices" for v in sizes) + " |")
    print("|---|---|" + "--:|" * len(sizes))
    for name in names:
        cells = []
        for v in sizes:
            t = times[(*name, v)]
            q = [statistics.median(t["zenc"][m]) / statistics.median(t[other][m]) for m in t["zenc"]]
            lo, hi = f"{min(q):.2g}", f"{max(q):.2g}"
            cells.append(lo if lo == hi else f"{lo} to {hi}")
        print(f"| {name[0]} | {name[1]} | " + " | ".join(cells) + " |")
    print()
