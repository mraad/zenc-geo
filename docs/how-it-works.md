# How it works

This document explains the modules, the algorithms and the results that each module gives.

**Contents:** [1. Architecture](#1-architecture) · [2. Project layout](#2-project-layout) · [3. Binding](#3-how-the-binding-works) · [4. Native port](#4-how-the-native-port-works) · [5. Intersection](#5-intersection-and-relation) · [6. Buffer](#6-buffer) · [7. Predicates](#7-spatial-predicates) · [8. Join](#8-join) · [9. Sources](#9-sources) · [10. General geometries](#10-general-geometries)

## 1. Architecture

A program imports only the modules that it needs. The native modules do not use GEOS. Only `geos.zc` uses GEOS.

<p align="center"><img src="images/modules.png" width="640" alt="Diagram: your program imports native.zc, overlay.zc, buffer.zc, relate and geos.zc; only geos.zc uses the GEOS library"></p>

*Figure 1. The modules and the libraries that they use.*

| Module | Input | Result | Needs GEOS |
|---|---|---|---|
| `native.zc` | Polygon with one ring, as WKB or coordinates | Area, centroid, convex hull, point in polygon | No |
| `overlay.zc` | Two simple polygons without holes | Relation, area and rings of the intersection, or an error | No |
| `buffer.zc` | One simple polygon without holes, and a distance | Area and rings of the buffer, or an error | No |
| `relate/` | Geometries of any 2D type | Predicates, DE-9IM, validation, repair, WKB, measurements, hulls and proximity | No |
| `geos.zc` | GEOS geometries | All functions of the GEOS C API | Yes |

Predicates in `relate/` use exact decisions for valid shapes with finite coordinates. `overlay.zc` and `buffer.zc` give an error if they cannot decide. They do not give a wrong area. For this input, call GEOS.

## 2. Project layout

| Path | Contents |
|---|---|
| `geos.zc` | GEOS binding: `include <geos_c.h>` and checked wrappers. |
| `native.zc` | Native Zen C port: WKB read, area, centroid, convex hull, point in polygon. |
| `overlay.zc` | Native intersection and relation of two simple polygons (section [5](#5-intersection-and-relation)). |
| `buffer.zc` | Native buffer of a simple polygon by a positive or negative distance (section [6](#6-buffer)). |
| `relate/` | The spatial predicates (section [7](#7-spatial-predicates)). `relate/wkb.zc` reads WKB of all 2D types. `relate/valid.zc` checks a geometry and `relate/repair.zc` repairs it. |
| `tests/test_wkb.zc` | Tests for the WKB reader: GEOS gives the same geometry, and bad bytes give an error. |
| `tests/test_relate.zc`, `tests/test_robust.zc`, `tests/test_batch.zc` | Tests for the spatial predicates, their arithmetic and the batch calls. |
| `tests/test_repair.zc` | Tests for the range check, the validity and the repair. |
| `tests/parity/` | Comparison of `relate/` with GEOS: test files, random pairs, `repair.sh` for validity and repair, and `farm.sh` for more than one machine. |
| `join.zc` | Polygon and tile join: GEOS, native and raster methods, threads and shards (section [5.8 of benchmarks.md](benchmarks.md#58-the-join-an-index-and-threads-help-a-raster-filter-does-not)). |
| `records.zc` | Reads the data file with `mmap`, and times the passes. Used by `bench.zc` and `join.zc`. |
| `minmax.h` | Minimum and maximum: a comparison on x86, `fmin` and `fmax` on arm64. The orientation test, without fused multiply-add. |
| `bench.zc` | Benchmark program for `zenc-geos` and `zenc-native`. |
| `tests/test_native.zc` | Tests for the native port. |
| `tests/test_geos.zc` | Tests for the binding, and GEOS against the native port (also 3,000 random intersection pairs, 6,000 pairs on a grid, 35,643 buffers, and map coordinates). |
| `tests/test_overlay.zc` | Tests for the native intersection and the relations. |
| `tests/test_together.zc` | Test that one program can import `relate/`, `overlay.zc` and `buffer.zc`. |
| `tests/test_buffer.zc` | Tests for the native buffer: closed-form area, hole, negative distance, bad input. |
| `examples/` | Programs that show how to use the modules (section [7 of setup.md](setup.md#7-run-the-examples)), their output, and a guide. `examples/pip/` is the point in polygon analysis. |
| `tests/test_examples.sh` | Runs the examples and compares their output with `examples/expected.txt`. |
| `tests/test_join.sh` | Runs the three join methods on 2,000 polygons and compares the area and the counts. |
| `tests.sh` | Runs all tests. |
| `docker/` | Image with gcc 16.2, GEOS and `zc` (section [8 of setup.md](setup.md#8-use-docker)), and the correction for the compiler issues #685 and #686. |
| `gen.zc` | Makes the data files for `run.sh` and `join.sh`. |
| `run.sh` | Builds, generates data, runs the implementations, compares checksums. The Rust programs are optional. |
| `bench-relate.sh`, `bench-relate.zc`, `bench-relate/` | Benchmark of the predicates with GEOS and Rust `geo`, and one kernel in three languages (section [5.12 of benchmarks.md](benchmarks.md#512-spatial-predicates-the-algorithm-makes-the-difference-not-the-language)). |
| `bench-batch.sh`, `bench-batch.zc` | Benchmark of batch calls on threads (section [5.13 of benchmarks.md](benchmarks.md#513-batch-calls-scale-over-threads)). |
| `join.sh` | Runs the join benchmark on one machine and compares the checksums. |
| `dist.sh` | Runs one join on more than one machine over `ssh`. |
| `zenc.json` | The version, and the list that tells `zc` that the GEOS C types are C types. |
| `results-*.csv` | Raw results of the runs in section [3 of benchmarks.md](benchmarks.md#3-times). `results-join.csv` and `results-dist.csv` have the join runs of section [5.8 of benchmarks.md](benchmarks.md#58-the-join-an-index-and-threads-help-a-raster-filter-does-not). A name such as `xeon48-fmin-round1` is a test of a different setting: `fmin` or a comparison, the raster cell, or the number of threads (`scale`). `results-relate-*.csv`, `results-height-first.csv` and `results-kernel.csv` have the runs of section [5.12 of benchmarks.md](benchmarks.md#512-spatial-predicates-the-algorithm-makes-the-difference-not-the-language), and `results-batch-*.csv` those of section [5.13 of benchmarks.md](benchmarks.md#513-batch-calls-scale-over-threads). `results-compilers.csv` has the compiler runs of section [5.9 of benchmarks.md](benchmarks.md#59-a-newer-c-compiler-helps-on-x86). |
| `docs/summarize.py` | Prints the tables of section [3 of benchmarks.md](benchmarks.md#3-times) from one results file, or the tables of section [4 of benchmarks.md](benchmarks.md#4-ratios) from one argument for each machine type. |
| `docs/relate_table.py`, `docs/batch_table.py` | Print the tables of sections [5.12 of benchmarks.md](benchmarks.md#512-spatial-predicates-the-algorithm-makes-the-difference-not-the-language) and [5.13 of benchmarks.md](benchmarks.md#513-batch-calls-scale-over-threads). |
| `docs/*.md`, `docs/images/` | This documentation. |
| `docs/figures.py` | Draws the figures from the result files: `uv run docs/figures.py`. |
| `docs/zc-findings/` | A small program that shows the open Zen C compiler problem of section [2 of zenc-notes.md](zenc-notes.md#2-open-the-generic-sort-cannot-sort-a-struct-685). |

## 3. How the binding works

Zen C reads C headers directly. The file `geos.zc` has one line to get the GEOS C API:

```zc
include <geos_c.h>
```

After this line, Zen C code calls each GEOS function as the header declares it. There is no declaration to write for each function. Compare this with hare-geo: Hare needs one `@symbol` declaration for each GEOS function (`geos/ffi.ha`).

`geos.zc` adds small checked wrappers, as hare-geo does:

- A wrapper that makes a geometry returns `NULL` on failure.
- Other wrappers return `false` or `-1` on failure.
- GEOS sends error messages to a callback. A Zen C function is the callback. It copies the last message into a buffer. `geos_lasterr()` returns it.

```zc
let g_geos_lasterr: char[512];

fn geos_on_error(msg: const char*, _userdata: void*) {
    snprintf(&g_geos_lasterr[0], 512, "%s", msg);
}

fn geos_area(ctx: GEOSContextHandle_t, g: const GEOSGeometry*, out: f64*) -> bool {
    return GEOSArea_r(ctx, g, out) != 0;
}
```

Zen C does not know the C typedefs `GEOSGeometry` and `GEOSContextHandle_t`. It warns: "Unknown type ... (assuming external C struct)". The file `zenc.json` lists these types under `c_types`. `zc` reads this file from the current directory, and the warnings stop.

## 4. How the native port works

`native.zc` has the same five algorithms as hare-geo's `native/native.ha`. There are two differences: the area uses x relative to the first vertex, and the centroid of a ring with area 0 is the middle of its envelope (not NaN).

- A polygon is a pointer to interleaved x, y values and a length: `struct Polygon { p: f64*; len: usize; }`. The loops index the pointer. There are no bounds checks, as in C.
- `parse_polygon` and `parse_point` return `Result<Polygon>` and `Result<Point>`. A wrong byte order, geometry type, ring count or length gives `Err`.
- The WKB reader reads each `f64` with `memcpy`. At `-O3`, clang makes one load instruction for each read (`ldr d0, [x0, x1]` on arm64).
- The convex hull sorts the points with `sort_points`. This is a copy of the quicksort in Zen C's `std/sort.zc`, with a `point_lt` function for the comparison. The compiler inlines the comparison. Section [zenc-notes.md](zenc-notes.md) tells why the code does not use `std/sort.zc` directly.

## 5. Intersection and relation

`overlay.zc` intersects two simple polygons (no holes, no self-intersection). It is based on the Greiner-Hormann clipping algorithm, with the entry and exit labels of Foster, Hormann and Popa (2019), and with the envelope short cut of the GEOS OverlayNG code.

<p align="center"><img src="images/intersection.png" width="640" alt="Three steps: two polygons with their crossings, the crossings with entry and exit labels, and the result polygon"></p>

*Figure 2. The crossings divide the two boundaries. The result follows one ring from an entry to an exit, then the other ring.*

1. If the envelopes do not meet, the polygons are disjoint.
2. Only the edges inside the common envelope are tested. A sweep over the edges, sorted by minimum x, finds the crossings. With more than 256 vertices in the two polygons together, the sweep goes along the longer side of the common envelope.
3. Each crossing is inserted into both rings, in the order of the edge and then of the position on that edge, and labeled entry or exit.
4. The result rings are traced from the entry nodes. The intersection of two simple polygons has no holes.
5. Without crossings, a point-in-polygon test gives within, contains or disjoint. If the boundaries only meet, each edge is cut at its contacts. The side of each piece then gives touches, within or contains.
6. If the boundaries meet and the interiors cross, the result is `Err`. The caller decides.

The function returns the area and the relation. It uses one scratch buffer that grows and is used again, so a join makes no allocation for each pair. See [`examples/intersection.zc`](../examples/intersection.zc).

Time for one pair with 34,000 vertices in each polygon and a jagged north-south border (Mac, in use, 2026-12-20, one run):

| Pair | Before | Now |
|---|--:|--:|
| Neighbours with a common border | 5.8 s to 11.1 s | 10 ms |
| Polygons that overlap | 2.8 s to 5.9 s | 4 ms |

The earlier code always sorted along x, so almost all border edges were compared with each other.

## 6. Buffer

`buffer.zc` makes the buffer of a simple polygon for a positive (outward) or negative (inward) distance, with round joins and 8 segments for each quarter circle. These are the GEOS defaults. The method is the raw offset curve with a winding-number filter (Chen and McMains, 2005). Clipper2 (offset, then a union with the NonZero fill rule) and GEOS (depth labels) use the same idea.

<p align="center"><img src="images/buffer.png" width="640" alt="Three steps: a polygon with a narrow inlet, the raw offset curve that crosses itself in the inlet, and the final buffer"></p>

*Figure 3. The raw offset curve crosses itself in the narrow inlet. The boundary of the buffer keeps only the pieces with winding number 0 on the outer side. The drawing is simplified: GEOS adds points near a concave corner.*

1. The curve is on the outer side of the polygon for a positive distance, and on the inner side for a negative distance. The raw offset curve is made exactly as in GEOS 3.15.1 (`OffsetCurveBuilder`, `OffsetSegmentGenerator`, `BufferInputLineSimplifier`): the same vertex order, side rule, simplification tolerance (1 % of the distance), arc steps and snap distances. Thus the curve has the same vertices as the GEOS curve.
2. The raw curve crosses itself at concave corners and in narrow inlets. On the inner side, it crosses itself at narrow necks. A sweep over the curve edges, sorted by minimum x, finds the crossings.
3. The buffer is the region that the curve goes around at least once. At the leftmost vertex, the outside has winding 0. Each crossing changes the winding by +1 or −1. Thus one walk along the curve gives the winding on the right side of each piece.
4. The pieces with winding 0 on the right side are the boundary. The program links them into rings: shells, and a hole where a bay closes. A negative distance can divide a polygon into more than one shell.
5. If the curve touches itself without a proper crossing, the function returns `Err`.

A negative distance can remove the polygon. Then the result has area 0 and no rings. The winding filter finds most of these cases. Three tests from GEOS find the others, because a curve that turns fully inside out can keep its orientation:

- The envelope is narrower than 2 times the distance.
- The distance is larger than the inradius of a triangle.
- The ring has fewer than 9 points, and no point of its curve is at the buffer distance from the ring.

The function returns the area and the number of rings. The rings are in the scratch buffers. A distance of 0, NaN or infinity gives `Err`. See [`examples/buffer_zone.zc`](../examples/buffer_zone.zc).

## 7. Spatial predicates

The DE-9IM matrix has nine values. Each value is the dimension of the common part of two sets: the interior, the boundary or the exterior of each geometry. 2 is an area, 1 is a line, 0 is a point, and F is empty. Each predicate is a rule for these values.

<p align="center"><img src="images/matrix.png" width="640" alt="Two squares that overlap and their DE-9IM matrix 212101212"></p>

*Figure 4. Two polygons that overlap, and their DE-9IM matrix.*

`relate/` has the ten OGC predicates (equals, disjoint, intersects, touches, crosses, within, contains, overlaps, covers, covered by), the DE-9IM matrix, and the matrix with a pattern. It accepts all 2D types, also empty, invalid and mixed input. It does not use GEOS.

```zc
import "relate/relate.zc"

let g = geom_new();
geom_begin(g, G_POINT);
geom_ring(g);
geom_xy(g, 1.0, 2.0);
geom_end(g);
if (!geom_done(g)) { /* g.err has the cause */ }

let s = rel_scratch();               // one for each thread, for all calls
let r = rel_intersects(g, other, s); // 1 true, 0 false, 2 error
let m: char[16];
rel_relate(g, other, &m[0], s);      // "0FFFFF212"

let p = rel_prepare(g);              // for many calls with the same g; threads can share p
r = rel_prepared_op(REL_CONTAINS, p, other, NULL, s);
rel_prepared_free(p);
```

[`examples/predicates.zc`](../examples/predicates.zc) is a full program. `relate/batch.zc` runs many pairs on threads, as in [`examples/geofence.zc`](../examples/geofence.zc). `out[i]` is the result for `as[i]` and `bs[i]`, and is the same for every number of threads. The last argument is the largest number of threads; small batches use fewer.

```zc
import "relate/batch.zc"

rel_batch(REL_INTERSECTS, as, bs, n, NULL, out, NULL, 8);
rel_prepared_batch(REL_CONTAINS, p, bs, n, NULL, out, NULL, 8);
```

The batch asks the processor for the next geometries before it needs them (prefetch). If the geometries lie in no order in memory, this makes one point against a prepared polygon more than two times as fast.

`relate/index.zc` has two ways to build its tree:

- `tree_build` has the node order of GEOS. Some results of the engine need this order. For 5,000,000 points it takes 0.84 s.
- `tree_build_search` is for searches, where the order does not matter. It uses threads. It sorts the boxes by x, and then makes a small tree for each slice of x. For the same points it takes 0.18 s on one thread and 0.05 s on 10.

`rel_join` (`relate/pairs.zc`) compares two lists, and gives the pairs for which an operation is true, as in [`examples/pip/pip.zc`](../examples/pip/pip.zc). The index, the search and the comparisons all use the threads. The result is the same for each number of threads. Pairs without an answer are counted, and the result has the first one. `REL_DISJOINT`, `REL_RELATE` and `REL_PATTERN` give an error for each pair.

For valid shapes with finite coordinates, the results are exact. GEOS 3.15.1 rounds the point where two edges cross, so it can be wrong. `relate` does not round there:

- A fast test with normal numbers gives the sign of a determinant if the sign is sure. If not, `exact.zc` calculates it with large integers.
- The point where two edges cross is not stored as a rounded point only. The program keeps the two edges, and compares such points exactly if they are near each other.
- If coordinates are very large or very small, the program first multiplies both shapes by a power of 2. This does not round.

The judge is `../blood-geo/parity/exact.py`. It uses fractions and the definition of the matrix, and no code of GEOS or of this project. The table gives the runs on 2026-12-29:

| Test (`tests/parity/run.sh`) | Valid pairs | Wrong answers |
|---|--:|--:|
| `--exact-suite`: GEOS and JTS test files, and hand-written cases | 4,453 | 0 |
| `--exact 40000 --seed 11`: random pairs | 26,334 | 0 |
| `--exact 600 --seed 12 --big`: large random pairs | 404 | 0 |

Invalid shapes, NaN and infinity have no exact answer. There the method is that of JTS.

### The earlier comparison with GEOS

Until version 0.2.0 the goal was the same result as GEOS, also where GEOS is wrong. The tests compared each call in both argument orders:

<p align="center"><img src="images/parity.png" width="640" alt="Diagram: a pair of shapes goes to relate and to GEOS, and the results of each call are compared"></p>

*Figure 5. The parity test. GEOS runs in a separate process, because some inputs stop it.*

| Test | Pairs | Equal results | Mismatches |
|---|--:|--:|--:|
| GEOS and JTS test files, and hand-written cases | 4,735 | 197,858 | 0 |
| Random pairs | 80,000,000 | 3,359,959,492 | 0 |
| Random pairs with NaN and infinity | 16,000,000 | 628,801,708 | 0 |
| Large random pairs (30 to 179 vertices in each ring) | 2,000,000 | 83,999,004 | 0 |

The table is from the first complete version with prepared geometries. The changes after it have their own runs, also without a mismatch: 98,000,000 pairs for the vector instructions, 24,500,000 for the batch calls, 10,000,000 from a clean clone of the final code (seed 99), and 6,050,000 for the height-first step of the point-in-ring test. Each call runs with and without a prepared geometry. The random pairs ran on four Linux machines: `farm.sh 80000000 501`, `farm.sh 16000000 502 --nonfinite` and `farm.sh 2000000 503 --big`. In 1,028,338 of the pairs with NaN, GEOS refuses to build one of the two geometries, and so does `relate`.

These numbers are for the code before the exact arithmetic. [`relate-design.md`](relate-design.md) has the design and the sources. [`tests/parity/known.md`](../tests/parity/known.md) has the decisions.

### Geometry ingestion

Use `ingest_wkb` before a join or measurement when the WKB comes from outside.
The low-level readers still accept structurally sound but topologically
invalid input. They do not silently repair it.

| Mode | Valid input | Invalid input |
|---|---|---|
| Strict | Accept unchanged | Reject |
| Repair | Accept unchanged | Try to repair topology, then validate the result and check its bounds |
| Audit | Report only | Report only |
| Quarantine | Accept unchanged | Mark for separate storage |

Only accepted and repaired records return geometry. Audit returns no geometry,
even on success. In quarantine mode, save the original bytes, record ID and
diagnostic when the status is `INGEST_QUARANTINED`. The library performs no file I/O.
A bad policy, such as inverted bounds, rejects the call in every mode.

The parser enforces the supplied input budgets first. Malformed bytes,
non-finite coordinates and coordinates outside the optional inclusive
rectangle never enter repair. A point encoded with two NaNs means an empty
point. Empty geometries are valid. The CSV point-in-polygon example uses
strict mode and additionally requires one coordinate per point. A failed
row stops the join and preserves the previous result.

For example, use these limits for one record of longitude and latitude data.
Keep the rectangle alive while the policy refers to it.

```zc
import "relate/ingest.zc"

let limits = WkbLimits { max_bytes: 1048576, max_elements: 1024,
    max_rings: 4096, max_vertices: 50000, max_depth: 16 };
let policy = ingest_strict(limits);
let degrees = Rect { x0: -180.0, y0: -90.0, x1: 180.0, y1: 90.0 };
policy.bounds = &degrees;
policy.mode = INGEST_REPAIR;
policy.clearance = 0.000001;
policy.max_checks = 100000;
let report: IngestReport;
let g = ingest_wkb(bytes, n, policy, &report);
if (g != NULL) { geom_free(g); }  // after use
```

Choose `INGEST_STRICT`, `INGEST_REPAIR`, `INGEST_AUDIT` or
`INGEST_QUARANTINE`. Read `report.status` and `report.error` (NULL on
success), `report.issue` for the original topology and `report.repair_error`
for a failed repair. Free the returned geometry once.

For a bow tie with vertices (0,0), (2,2), (2,0), (0,2), (0,0), strict mode
reports a self-intersection. Repair returns two triangles of total area 2
and retains the original issue. Check the output type and emptiness before
using it. Repair can split a polygon or discard collapsed parts. Input
budgets do not bound the size or running time of a repair.

Warnings describe the original record after the coordinate checks. They
never move coordinates or reject a valid geometry.

- `extreme` flags any nonzero coordinate with magnitude below 1e-50 or above 1e50.
- `clearance` is a finite distance in XY units. Zero disables the scan.
  A positive value tests vertices against segments and isolated points in
  the same record, including across rings. Shared endpoints alone do not
  trigger a warning. Short nonzero edges also count. For example, the line
  (0,0), (4,0), (2,0.125) sets `near` at 0.125 but not at 0.124.
- `max_checks` bounds the number of visits, including incident edges and
  empty rings. The scan stops at the first hit. If the budget runs out
  first, `incomplete` is true and a false `near` is inconclusive. This
  diagnostic does not test other records or guarantee agreement with GEOS.

#### Read the policy report

Start in strict mode when a rejected record should stop a load. Use audit
to count problems before importing a file. To keep loading the good rows,
use quarantine and route each flagged row to a separate destination.

The following check uses the same WKB bytes twice. Assume `bytes` holds
the bow tie above and `policy` has the limits from the example. Both calls
should report the same issue. Neither call changes the input.

```zc
policy.mode = INGEST_AUDIT;
let audit: IngestReport;
let checked = ingest_wkb(bytes, n, policy, &audit);
assert(checked == NULL && audit.status == INGEST_AUDITED, "audit only");
assert(audit.issue.kind == ISSUE_SELF_INTERSECTION, "crossing");

policy.mode = INGEST_QUARANTINE;
let flagged: IngestReport;
let result = ingest_wkb(bytes, n, policy, &flagged);
assert(result == NULL && flagged.status == INGEST_QUARANTINED, "set aside");
assert(flagged.issue.kind == audit.issue.kind, "same issue");
```

| Input and mode | Expected report | What to do |
|---|---|---|
| Valid point, audit | `INGEST_AUDITED`, no error, no geometry | Count it as valid. |
| Bow tie, quarantine | `INGEST_QUARANTINED` with a self-intersection | Save the ID, original WKB and issue together. |
| Bow tie, repair | `INGEST_REPAIRED` with the original issue and a valid output | Check for a multipolygon before using it. |
| Bow tie with a four-vertex budget, repair | `INGEST_REJECTED` during decoding | Count the closing vertex. This ring needs five. |
| Valid line with a small gap, strict | `INGEST_ACCEPTED`, possibly `near` | Inspect the warning without changing the line. |

Check the status first. An empty error field alone does not authorize use
of a geometry. An invalid policy is a configuration error, even in
quarantine mode. Correct the settings before processing more rows.

The [CSV example](../examples/pip/pip.zc) stops on the first bad row. The
[repair example](../examples/predicates.zc) shows how to use a repaired record.

### Check and repair

For an existing geometry, call the individual checks directly.

```zc
import "relate/repair.zc"

let degrees = Rect { x0: -180.0, y0: -90.0, x1: 180.0, y1: 90.0 };
if (!geom_fits(g, degrees)) { /* a coordinate is outside the limits, NaN or infinite */ }
let v = rel_is_valid(g);             // 1 valid, 0 not valid, 2 error: the result of GEOSisValid
let why = 0;
let good = rel_repair(g, &why);      // a new geometry for geom_free, or NULL
```

`rel_repair` uses the rules of GeometryFixer in JTS, which is the "structure" method of `GEOSMakeValid`:

- A ring covers the area that it goes around. A ring in the shape of an 8 becomes two polygons.
- A hole is removed from its shell. A hole outside its shell becomes a polygon.
- The parts of a multipolygon are joined.
- Points with a NaN or an infinity, and parts of an area without a width, are removed.
- A valid geometry does not change.

The result is NULL in two cases. `REPAIR_OUT_OF_RANGE`: the geometry is not valid, and a coordinate other than 0 is below 1e-50 or above 1e50 without its sign. `REPAIR_UNSETTLED`: because of rounding, the edges cross again after each cut. This is very rare.

The function cuts all edges where they meet, and sorts the edges around each point. Then it goes over the faces between the edges, and counts how many times each ring goes around a face. This count shows which faces are in the area.

`tests/parity/repair.sh 600000 302` compares both functions with GEOS on random shapes. Seed 302 gave 1,174,132 equal validity results and 209,327 repairs, with 0 mismatches. A repair must be valid for GEOS and cover the same area, within 1e-11 of the largest coordinate. [`known.md`](../tests/parity/known.md#repair) has the known differences.

The method is RelateNG by Martin Davis, from the JTS Topology Suite ([`relate/LICENSE-JTS.txt`](../relate/LICENSE-JTS.txt)).

## 8. Join

`join.zc` finds the relation of each polygon and each tile whose envelopes meet, and adds the areas of the intersections.

1. The program maps the data file into memory.
2. It reads the polygons of its shard.
3. It puts the tiles into a uniform grid. The side of a grid cell is 1.0.
4. For each polygon, the grid gives the candidate tiles.
5. The raster method first examines the candidates on a grid of small cells. It can decide disjoint and within without geometry.
6. `intersect` gives the relation and the area of each candidate that is not decided.
7. Each thread takes blocks of 64 polygons and keeps its own sums. The program adds the sums after all threads stop.

The tiles divide the plane. Thus the total area of the intersections is equal to the sum of the polygon areas. If the two values are different, the program stops with exit status 1.

| Method | Index | Filter | Exact step | Threads |
|---|---|---|---|---|
| `geos` | GEOS STRtree | Prepared polygon: disjoint and contains | `GEOSIntersection` | 1 |
| `native` | Uniform grid | None | `intersect` | 1 or more |
| `raster` | Uniform grid | Two-class raster (APRIL) | `intersect` | 1 or more |

`dist.sh` runs one join on more than one machine. It gives each machine a range of polygons in proportion to its speed in a calibration run. Section [5.8 of benchmarks.md](benchmarks.md#58-the-join-an-index-and-threads-help-a-raster-filter-does-not) has the times.

## 9. Sources

- G. Greiner and K. Hormann. Efficient clipping of arbitrary polygons. ACM Transactions on Graphics, 1998.
- E. L. Foster, K. Hormann and R. T. Popa. Clipping simple polygons with degenerate intersections. Computers & Graphics: X, 2019.
- X. Chen and S. McMains. Polygon offsetting by computing winding numbers. 2005.
- T. Georgiadis and N. Mamoulis. Raster Intervals: an approximation technique for polygon intersection joins. SIGMOD 2023.
- M. Davis. RelateNG, in the JTS Topology Suite. [`relate-design.md`](relate-design.md) has the sources of the predicates.

## 10. General geometries

### Bounded input and joins

Use `geom_from_wkb_limited(bytes, n, limits)` for external input. A 2D point
fits `WkbLimits { max_bytes: 21, max_elements: 1, max_rings: 1, max_vertices: 1, max_depth: 1 }`.
Each field is inclusive. The root has depth one. Empty points use a ring slot but no vertices.
All members share the budget. The builder stops at depth 64 except for polygon leaves
of a multipolygon at depth 64. An explicit budget counts those leaves too.
Check `geom_done` and call `geom_free` even after an error.
Range checks include holes. Patterns must have nine valid symbols before any shortcut.
Joins reuse the right tree across groups of 128 left inputs. Output space still grows with matches.

### Find the first validation issue

Call `rel_validation_issue(g, &issue)` with a `ValidationIssue`. The return code
is the same as for `rel_is_valid`. Read the issue only for REL_FALSE.
Indexes start at zero in the original geometry. For example, a hole outside the
shell of a simple polygon gives ISSUE_HOLE_OUTSIDE with first = 1.
ISSUE_NONFINITE gives the vertex. ISSUE_TOO_FEW and ISSUE_SELF_INTERSECTION
give the ring. ISSUE_RING_INTERSECTION gives both rings. ISSUE_NESTED_HOLES
gives the inner and outer rings. ISSUE_NESTED_SHELLS gives the inner and outer
elements. ISSUE_DISCONNECTED gives the polygon element.

### Write a geometry

Use `let bytes = geom_to_wkb(g, &n);` for little-endian 2D WKB or
`geom_to_wkb_ordered(g, 0, &n)` for big-endian. Check for NULL and
call `free(bytes)` after use. Each member may have its own byte order on input.
The writer preserves member order and writes standalone rings as lines.
No Z, M or SRID fields are accepted. Writing does no repair.

### Planar measurements

Pass a complete Geom and an output pointer. REL_TRUE writes the result.
REL_ERROR means nonfinite input. Empty geometries have zero area, length
and perimeter. An empty centroid returns REL_FALSE and leaves the point alone.

For a 10 by 10 square with a centered 2 by 2 hole, `rel_area(g, &v)` gives
96. `rel_length(g, &v)` counts only lines and standalone rings, so it gives
0. `rel_perimeter(g, &v)` includes those lines and all polygon boundaries,
so it gives 48. `rel_centroid(g, &p)` gives (5,5). Units are Cartesian XY.
Members contribute independently. No union or repair takes place.

Length and perimeter use compensated addition for moderate coordinates.
For coordinates outside that range they sum the binary64 segment lengths
on an integer grid and round the total once. For example, with M equal
to the largest finite binary64 value and u = 2⁹⁶⁹, lengths M, u, u round
to positive infinity. Lengths M − 4u, 3u, 2u round to M.

The exact path puts binary64 coordinates on a shared integer grid. It sums
signed determinants and first moments, then rounds once to nearest with ties
to even. Holes subtract regardless of winding. Without area, the centroid
uses segment midpoints weighted by length. Without length, it averages one
point per nonempty ring. Lengths use hypot and compensated addition.

### Convex hull

Call `let h = rel_convex_hull(g);`, check `geom_done(h)` and release it with
`geom_free(h)`. Empty input gives an empty collection. Repeated copies of
one point give a point. Collinear points give a line between the extremes.
Other inputs give a closed polygon. For at least 64 moderate vertices, four
extremes remove interior candidates before sorting. Exact turns decide pruning
and the two monotone chains.

### Separation

Use `rel_distance(a, b, &d, scratch)` with a per-thread `rel_scratch()`.
Release it with `rel_scratch_free`. An empty input gives REL_FALSE.
A point in the center of a square hole of side two is one unit from the polygon.
Intersections give zero. Packed trees bound the search in both directions.
Exact squared fractions decide which candidate wins. The final square root
uses a scaled binary64 value. Do not compare this rounded distance to a threshold.

Use `rel_dwithin(a,b,1.0,scratch)` to include the boundary. It compares
squared distances before rounding and stops on the first match. For (0,0)
and (1,1e-100) it gives REL_FALSE. A negative radius or empty input gives
REL_FALSE. Nonfinite radii or coordinates give REL_ERROR.
`rel_nearest_points(a,b,&p,&q,scratch)` gives p on a and q on b, or REL_FALSE
for an empty input. Intersections give the same point twice. At a tie any
minimizer is valid. Projections and crossings round once per ordinate.

A compact single shell can use exact coordinate differences. For example
a 12.5 by 8.25 parcel at (500000,4200000) has area 103.125. TwoSum and
split products give a corrected sum. Accept only if the correction plus
2e-30 n³ times the box area fits inside the nearer rounding boundary.
Otherwise accumulate four terms per ring. Any lost bit restarts that ring
with integers. The grid uses 256 fractional bits per factor on moderate input.

Centroid uses two lanes for consecutive edges. A repeated final endpoint
fills an unused lane. For compact shells with at least 16 vertices, first
try ordinary products about the box center. Retry with split products on
each eligible translated axis. Both coordinates must pass a residual check.
The check bounds the error in N + 3(origin - q)W, where W is twice the
signed area, N is the local first moment sum, and q is the proposed
coordinate. Require |W| above 1024 times the error bound. Divide the
residual bound by 2.99 |W| and compare with half the smaller adjacent gap.
Use the expansion and integer paths for any uncertain result. Both
estimates stop at 16384 stored coordinates. Do not enable fast math or
floating-point contraction.

With only one query vertex, a direct scan checks each segment box once.
It uses the same exact comparisons as the tree and skips the reverse scan.

Construction also caps vertices at 1,073,741,823. Some generated loops
use a signed 32-bit index over both ordinates. Set lower WKB budgets
appropriate for the caller. The implementation still uses the existing
allocator, which aborts if the host runs out of memory.

For a point against moderate coordinates, the nearest vertex gives an upper
bound for distance to any segment. Compare its squared distance to the squared
distance to each segment box. Each nonzero difference and square stays normal.
A squared sum has at most four rounding steps along a path, counting the
subtraction twice. A factor of 1 + 4e-15 covers both bounds. Only a box
strictly beyond the padded limit can be skipped. Exact fractions decide
the survivors, including tied projections. Extreme coordinates and radius
queries bypass this filter.

For two sets of vertices, visit the child with the smallest maximum axis
gap first. This can tighten the search radius before the other children.
Recheck each remaining child against the new bound. Equal ranks and
infinite gaps only change the visit order.

### Many parts

The edge tree already sorts chains and repair has its own ring tree. When
both geometries have at least 64 elements, a finite comparison can also
index the moderate polygon edges by height. This includes intersects.
The slab edges are in geometry order. Only rings marked by the ray
can contribute, so location no longer visits every element after the
index lookup. A hole subtracts from its own shell. A multipolygon keeps
the first member that covers the query. Separate polygons in a collection
still use the shared-edge rule. Uncertain crossings use the full scan.

### Shared contacts

For large sets of finite contacts, keep a section once per side, segment
and exact vertex. The small path can store a fixed prefix of duplicates.
Proper crossings still keep their defining edges. The hash treats negative
and positive zero alike. With 128 lines from each side at one endpoint,
the regression test stores 256 sections. Testing the pairs can still take
quadratic time. Validation also collapses repeated ring contacts on moderate
inputs. Extreme validation keeps contact pairs to preserve error ordering.

A prepared polygon or multipolygon answers intersects, disjoint, contains,
covers and touches for one point in a single pass through the slab at its
height. Process each shell before its holes. Skip rings whose boxes miss
the point. A point on a hole edge is covered and touches the polygon.
A point inside the hole can still be inside a later member. This path
does not allocate marks or write to the shared prepared geometry.
