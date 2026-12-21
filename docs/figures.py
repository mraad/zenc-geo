# /// script
# requires-python = ">=3.11"
# dependencies = ["matplotlib==3.10.*", "shapely==2.1.*"]
# ///
"""Draws the figures of the documentation from the results-*.csv files.

    uv run docs/figures.py [output directory]

Figure polygons.png also needs data/1000, which "./run.sh 1 3 1000" makes.
"""
import csv
import math
import pathlib
import statistics
import struct
import sys
from collections import defaultdict

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch
from shapely.geometry import Polygon

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "docs/images"
INK, MUTED, GRID = "#191919", "#666666", "#e4e4e4"
ZEN, GEOS, GEO = "#257de0", "#f47230", "#00b894"  # one color for each program, in all figures
MACHINES = ["m4pro", "xeon48", "e5", "orin", "spark"]
plt.rcParams.update({
    "font.family": "DejaVu Sans", "font.size": 10, "text.color": INK, "axes.labelcolor": MUTED,
    "xtick.color": MUTED, "ytick.color": INK, "axes.edgecolor": GRID, "axes.spines.top": False,
    "axes.spines.right": False, "axes.spines.left": False, "axes.grid": True, "grid.color": GRID,
    "axes.axisbelow": True, "axes.titlesize": 10, "axes.titlelocation": "left", "legend.frameon": False,
    "xtick.minor.size": 0, "ytick.major.size": 0})


def rows(name):
    with open(ROOT / name) as f:
        return list(csv.DictReader(f))


def medians(name, *key, value="median_ms"):
    """The median of the rounds for each key."""
    out = defaultdict(list)
    for r in rows(name):
        out[tuple(r[k] for k in key)].append(float(r[value]))
    return {k: statistics.median(v) for k, v in out.items()}


def save(fig, name):
    fig.savefig(OUT / name, dpi=200, facecolor="white", bbox_inches="tight", pad_inches=0.12)
    plt.close(fig)


def times_axis(ax, ticks):
    ax.set_xscale("log")
    ax.set_xticks(ticks, [f"{t:g}×" for t in ticks])
    ax.minorticks_off()
    ax.axvline(1, color=MUTED, lw=1)
    ax.grid(axis="y", visible=False)


def operations():
    t = medians("results-xeon96.csv", "impl", "op", "n")
    ops = [("load", "load (WKB)"), ("area", "area"), ("centroid", "centroid"), ("hull", "convex hull"),
           ("pip", "point in polygon"), ("intersection", "intersection"), ("buffer", "buffer 0.1")]
    fig, ax = plt.subplots(figsize=(6.4, 3.5))
    for y, (op, _) in enumerate(ops):
        base = t["rust-geos", op, "100000"]
        zen, geo = (t[i, op, "100000"] / base for i in ("zenc-native", "rust-geo"))
        ax.plot(geo, y, "s", color=GEO, ms=8, mec="white", mew=1.5, label="Rust geo" if y == 0 else None)
        ax.plot(zen, y, "o", color=ZEN, ms=9, mec="white", mew=1.5, label="Zen C native" if y == 0 else None)
        ax.annotate(f"{zen:.2f}", (zen, y), (0, 8), textcoords="offset points", ha="center", fontsize=8)
    ax.set_yticks(range(len(ops)), [name for _, name in ops])
    ax.set_ylim(len(ops) - 0.5, -0.7)
    times_axis(ax, [0.05, 0.1, 0.2, 0.5, 1, 2])
    ax.set_xlabel("Time ÷ GEOS time (log scale). The line at 1× is GEOS. Left is faster.")
    ax.legend(loc="lower center", bbox_to_anchor=(0.4, 1.0), ncols=2)
    save(fig, "operations.png")


def join():
    t = medians("results-join.csv", "machine", "impl", "n")
    fig, ax = plt.subplots(figsize=(6.4, 2.9))
    for y, m in enumerate(MACHINES):
        geos, zen = (t[m, i, "100000"] / 1000 for i in ("zenc-geos", "zenc-native"))
        ax.plot([zen, geos], [y, y], color=GRID, lw=3, zorder=1, solid_capstyle="round")
        ax.plot(zen, y, "o", color=ZEN, ms=9, mec="white", mew=1.5, label="Zen C native" if y == 0 else None)
        ax.plot(geos, y, "D", color=GEOS, ms=8, mec="white", mew=1.5, label="GEOS" if y == 0 else None)
        ax.annotate(f"{zen:.2f} s", (zen, y), (-9, 0), textcoords="offset points", ha="right", va="center", fontsize=8.5)
        ax.annotate(f"{geos:.1f} s", (geos, y), (9, 0), textcoords="offset points", va="center", fontsize=8.5)
        ax.annotate(f"{geos / zen:.0f}×", ((zen * geos) ** 0.5, y), (0, 4), textcoords="offset points", ha="center",
                    fontsize=8.5, color=MUTED)
    ax.set_yticks(range(len(MACHINES)), MACHINES)
    ax.set_ylim(len(MACHINES) - 0.5, -0.6)
    ax.set_xscale("log")
    ax.set_xlim(0.4, 250)
    ax.set_xticks([1, 10, 100], ["1 s", "10 s", "100 s"])
    ax.minorticks_off()
    ax.grid(axis="y", visible=False)
    ax.set_xlabel("Time of the join on one thread (log scale)")
    ax.legend(loc="lower center", bbox_to_anchor=(0.45, 1.0), ncols=2)
    save(fig, "join.png")


def threads():
    t = medians("results-batch-xeon192.csv", "impl", "op", "vertices", "threads")
    counts = sorted({int(k[3]) for k in t})
    fig, axes = plt.subplots(1, 2, figsize=(6.4, 3.3), sharey=True)
    for ax, op in zip(axes, ("intersects", "relate")):
        for impl, color, mark, name in (("geo", GEO, "s", "Rust geo"), ("geos", GEOS, "D", "GEOS"),
                                        ("zenc", ZEN, "o", "Zen C native")):
            ax.plot(counts, [t[impl, op, "100", str(c)] for c in counts], color=color, marker=mark, ms=6,
                    mec="white", mew=1, lw=2, label=name)
        ax.set_xscale("log", base=2)
        ax.set_yscale("log")
        ax.set_xticks([1, 4, 16, 64, 192], ["1", "4", "16", "64", "192"])
        ax.set_yticks([10, 100, 1000, 10000], ["10 ms", "100 ms", "1 s", "10 s"])
        ax.minorticks_off()
        ax.set_title(op)
        ax.set_xlabel("Threads")
    handles, names = axes[0].get_legend_handles_labels()
    fig.legend(handles, names, loc="lower center", bbox_to_anchor=(0.5, 0.96), ncols=3)
    save(fig, "threads.png")


def predicates():
    t = {m: medians(f"results-relate-{m}.csv", "impl", "workload", "op", "vertices") for m in MACHINES}
    names = list(dict.fromkeys((k[1], k[2]) for k in t["m4pro"]))
    fig, axes = plt.subplots(1, 2, figsize=(6.6, 4.2), sharey=True, gridspec_kw={"width_ratios": [1, 1.6]})
    for ax, other, color, title in zip(axes, ("geos", "geo"), (GEOS, GEO), ("÷ GEOS time", "÷ Rust geo time")):
        for y, (w, op) in enumerate(names):
            q = [t[m]["zenc", w, op, "1000"] / t[m][other, w, op, "1000"] for m in MACHINES]
            ax.plot([min(q), max(q)], [y, y], color=color, lw=6, solid_capstyle="round")
        times_axis(ax, [0.2, 0.5, 1] if other == "geos" else [0.01, 0.1, 1])
        ax.set_title(f"Zen C time {title}")
    axes[0].set_xlim(0.17, 1.3)
    axes[0].set_yticks(range(len(names)), [f"{w}: {op}" for w, op in names], fontsize=8.5)
    axes[0].set_ylim(len(names) - 0.4, -0.6)
    fig.supxlabel("Lowest to highest ratio of the five machines (log scale). Left of 1×, Zen C is faster.",
                  fontsize=9, color=MUTED, y=-0.02)
    save(fig, "predicates.png")


def compilers():
    t = medians("results-compilers.csv", "machine", "cc", "impl", "op", "n")
    ccs = [("gcc-13", "gcc 13.3"), ("gcc-14", "gcc 14.2"), ("gcc", "gcc 16.2"), ("clang-18", "clang 18.1"),
           ("clang-23", "clang 23.1")]
    fig, axes = plt.subplots(1, 3, figsize=(6.4, 2.6), sharey=True)
    for ax, m in zip(axes, ("xeon48", "e5", "spark")):
        ms = [t[m, cc, "zenc-native", "join", "100000"] for cc, _ in ccs]
        ax.barh(range(5), ms, color=ZEN, height=0.6)
        for y, v in enumerate(ms):
            ax.annotate(f"{v:,.0f}", (v, y), (3, 0), textcoords="offset points", va="center", fontsize=8.5)
        ax.set_xlim(0, 3500)
        ax.set_xticks([0, 1000, 2000], ["0", "1,000", "2,000"])
        ax.grid(axis="y", visible=False)
        ax.set_title(m)
    axes[0].set_yticks(range(5), [name for _, name in ccs])
    axes[0].invert_yaxis()
    fig.supxlabel("Join of 100,000 polygons on one thread, in ms", fontsize=9, color=MUTED, y=0.04)
    fig.tight_layout()
    save(fig, "compilers.png")


def shape(ax, ring, color, fill=True, **kw):
    xs, ys = zip(*(list(ring) + [ring[0]]))
    if fill:
        ax.fill(xs, ys, color=color, alpha=0.15, lw=0)
    ax.plot(xs, ys, color=color, lw=2, **kw)


def canvas(ax, title):
    ax.set_aspect("equal")
    ax.axis("off")
    ax.set_title(title)


def polygons():
    path = ROOT / "data/1000/polys.bin"
    if not path.exists():
        print("polygons.png: data/1000 is not there, left out")
        return
    data, at, rings = path.read_bytes(), 0, []
    for _ in range(3):
        size, = struct.unpack_from("<I", data, at)
        n, = struct.unpack_from("<I", data, at + 4 + 9)
        rings.append([struct.unpack_from("<2d", data, at + 4 + 13 + 16 * k) for k in range(n)])
        at += 4 + size
    fig, axes = plt.subplots(1, 2, figsize=(6.6, 3))
    canvas(axes[0], "Intersection: polygon i and i + 1")
    shape(axes[0], rings[0], ZEN)
    shape(axes[0], rings[1], GEOS)
    common = Polygon(rings[0]).intersection(Polygon(rings[1]))
    for part in getattr(common, "geoms", [common]):
        if part.geom_type == "Polygon":
            axes[0].fill(*part.exterior.xy, color=INK, alpha=0.45, lw=0)
    canvas(axes[1], "Join: a polygon and its tiles")
    x0, y0, x1, y1 = Polygon(rings[0]).bounds
    for i in range(math.floor(x0 / 0.5), math.ceil(x1 / 0.5)):
        for j in range(math.floor(y0 / 0.5), math.ceil(y1 / 0.5)):
            axes[1].add_patch(plt.Rectangle((i / 2, j / 2), 0.5, 0.5, fill=False, ec="#a8a8a8", lw=1))
    shape(axes[1], rings[0], ZEN)
    save(fig, "polygons.png")


def intersection():
    a = [(0, 0), (4, 0), (4, 3), (0, 3)]
    b = [(1, 1.2), (5.2, 0.8), (5.2, 4), (3.1, 1.9), (1.6, 4)]
    fig, axes = plt.subplots(1, 3, figsize=(6.8, 2.6))
    canvas(axes[0], "1. Find the crossings")
    canvas(axes[1], "2. Label them")
    canvas(axes[2], "3. Trace the result")
    common = Polygon(a).intersection(Polygon(b))
    nodes = []
    for (p, q) in zip(a, a[1:] + a[:1]):
        for (r, s) in zip(b, b[1:] + b[:1]):
            d = (q[0] - p[0]) * (s[1] - r[1]) - (q[1] - p[1]) * (s[0] - r[0])
            if d == 0:
                continue
            u = ((r[0] - p[0]) * (s[1] - r[1]) - (r[1] - p[1]) * (s[0] - r[0])) / d
            v = ((r[0] - p[0]) * (q[1] - p[1]) - (r[1] - p[1]) * (q[0] - p[0])) / d
            if 0 < u < 1 and 0 < v < 1:
                nodes.append((p[0] + u * (q[0] - p[0]), p[1] + u * (q[1] - p[1]), d < 0))
    for ax in axes[:2]:
        shape(ax, a, ZEN)
        shape(ax, b, GEOS)
    for ax in axes:
        ax.set_xlim(-0.3, 5.5)
        ax.set_ylim(-0.3, 4.4)
    axes[0].text(0.15, 0.2, "a", fontsize=11)
    axes[0].text(4.75, 1.05, "b", fontsize=11)
    for x, y, entry in nodes:
        axes[0].plot(x, y, "o", color=INK, ms=6)
        axes[1].plot(x, y, "o", color=INK, ms=6, mfc=INK if entry else "white", mew=1.5)
    axes[1].plot([], [], "o", color=INK, ms=6, label="a enters b")
    axes[1].plot([], [], "o", color=INK, ms=6, mfc="white", mew=1.5, label="a leaves b")
    axes[1].legend(loc="upper center", bbox_to_anchor=(0.5, 0.0), ncols=1, fontsize=8.5)
    shape(axes[2], a, GRID, fill=False)
    shape(axes[2], b, GRID, fill=False)
    for part in getattr(common, "geoms", [common]):
        shape(axes[2], list(part.exterior.coords)[:-1], INK)
    save(fig, "intersection.png")


def buffer():
    ring = [(0, 0), (5, 0), (5, 3), (3.1, 3), (2.7, 1.2), (2.3, 3), (0, 3)]  # counterclockwise, with an inlet
    dist, raw = 0.45, []
    for k, p in enumerate(ring):
        o, q = ring[k - 1], ring[(k + 1) % len(ring)]
        a0, a1 = (math.atan2(-(e[0] - s[0]), e[1] - s[1]) for s, e in ((o, p), (p, q)))
        turn = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
        steps = max(1, round(turn / (math.pi / 16))) if turn > 0 else 1
        for i in range(steps + 1):
            t = a0 + turn * i / steps
            raw.append((p[0] + dist * math.cos(t), p[1] + dist * math.sin(t)))
    fig, axes = plt.subplots(1, 3, figsize=(6.8, 2.3))
    for ax, title in zip(axes, ("1. Polygon", "2. Raw offset curve", "3. Winding number not 0")):
        canvas(ax, title)
        ax.set_xlim(-0.7, 5.7)
        ax.set_ylim(-0.7, 3.7)
        shape(ax, ring, ZEN)
    shape(axes[1], raw, GEOS, fill=False)
    done = Polygon(ring).buffer(dist, quad_segs=8)
    shape(axes[2], list(done.exterior.coords)[:-1], INK)
    save(fig, "buffer.png")


def matrix():
    a = [(0, 0), (3, 0), (3, 3), (0, 3)]
    b = [(1.8, 1.2), (4.8, 1.2), (4.8, 4.2), (1.8, 4.2)]
    fig, axes = plt.subplots(1, 2, figsize=(6.4, 2.8), gridspec_kw={"width_ratios": [1, 1.6]})
    canvas(axes[0], "Two polygons")
    shape(axes[0], a, ZEN)
    shape(axes[0], b, GEOS)
    axes[0].text(0.25, 0.3, "a", fontsize=11)
    axes[0].text(4.3, 3.6, "b", fontsize=11)
    ax = axes[1]
    canvas(ax, "")
    parts = ["interior", "boundary", "exterior"]
    for i in range(3):
        ax.text(-0.12, 2.5 - i, f"{parts[i]} of a", ha="right", va="center", fontsize=9)
        ax.text(i + 0.5, 3.12, f"{parts[i]}\nof b", ha="center", va="bottom", fontsize=8.5)
        for j in range(3):
            v = "212101212"[3 * i + j]
            ax.add_patch(plt.Rectangle((j, 2 - i), 1, 1, fc=["#eaf2fc", "#b5d2f5", "#7db0ec"][int(v)], ec="white", lw=2))
            ax.text(j + 0.5, 2.5 - i, v, ha="center", va="center", fontsize=13)
    ax.set_title("Matrix 212101212: overlaps", pad=38)
    ax.set_xlim(-1.5, 3.05)
    ax.set_ylim(-0.05, 3.1)
    save(fig, "matrix.png")


def boxes(name, size, items, arrows):
    """items: name -> (x, y, w, h, title, text, color); arrows: (from, to)."""
    fig, ax = plt.subplots(figsize=size)
    ax.set_xlim(0, size[0])
    ax.set_ylim(0, size[1])
    ax.axis("off")
    for x, y, w, h, title, text, color in items.values():
        ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.07", fc="white", ec=color, lw=1.6))
        lines = text.count("\n") + 1 if text else 0
        ax.text(x + w / 2, y + h / 2 + 0.085 * lines, title, ha="center", va="center", fontsize=9, weight="bold")
        if text:
            ax.text(x + w / 2, y + h / 2 - 0.095, text, ha="center", va="center", fontsize=8, color=MUTED)
    for s, e in arrows:
        (x0, y0, w0, h0), (x1, y1, w1, h1) = items[s][:4], items[e][:4]
        if x0 + w0 < x1:
            y = y0 + h0 / 2
            start, end = (x0 + w0, y), (x1, y if y1 < y < y1 + h1 and h1 >= h0 * 2 else y1 + h1 / 2)
        else:
            x = (max(x0, x1) + min(x0 + w0, x1 + w1)) / 2
            start, end = ((x, y0), (x, y1 + h1)) if y0 > y1 else ((x, y0 + h0), (x, y1))
        ax.annotate("", end, start, arrowprops={"arrowstyle": "-|>", "color": MUTED, "lw": 1.3, "shrinkA": 2, "shrinkB": 2})
    save(fig, name)


def diagrams():
    boxes("modules.png", (6.8, 3.0), {
        "app": (0.1, 2.35, 6.6, 0.5, "Your program", "", INK),
        "native": (0.1, 1.2, 1.2, 0.75, "native.zc", "measure", ZEN),
        "overlay": (1.45, 1.2, 1.2, 0.75, "overlay.zc", "intersect", ZEN),
        "buffer": (2.8, 1.2, 1.2, 0.75, "buffer.zc", "buffer", ZEN),
        "relate": (4.15, 1.2, 1.2, 0.75, "relate/", "predicates", ZEN),
        "geos": (5.5, 1.2, 1.2, 0.75, "geos.zc", "binding", GEOS),
        "libc": (0.1, 0.1, 5.25, 0.6, "C library and threads", "", MUTED),
        "libgeos": (5.5, 0.1, 1.2, 0.6, "GEOS", "C++ library", MUTED),
    }, [("app", m) for m in ("native", "overlay", "buffer", "relate", "geos")]
        + [(m, "libc") for m in ("native", "overlay", "buffer", "relate")] + [("geos", "libgeos")])
    boxes("parity.png", (6.8, 2.2), {
        "in": (0.1, 0.75, 1.5, 0.75, "Pair of shapes", "test file or random", INK),
        "zen": (2.2, 1.35, 1.7, 0.75, "relate/", "ten predicates, matrix", ZEN),
        "geos": (2.2, 0.1, 1.7, 0.75, "GEOS 3.15.1", "in a separate process", GEOS),
        "cmp": (4.4, 0.1, 0.95, 2.0, "Compare", "each call", INK),
        "out": (5.8, 0.75, 0.95, 0.75, "0", "mismatches", INK),
    }, [("in", "zen"), ("in", "geos"), ("zen", "cmp"), ("geos", "cmp"), ("cmp", "out")])


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for draw in (operations, join, threads, predicates, compilers, polygons, intersection, buffer, matrix, diagrams):
        draw()
