# Design of the spatial predicates

This document explains why `relate/` works as it does. It gives the sources, the design decisions, the test method and the results of the development. [`how-it-works.md`](how-it-works.md#7-spatial-predicates) tells how to call the predicates.

## 1. Approach

**Purpose.** The native intersection of zenc-geo accepts only simple polygons without holes, and its orientation test is not robust. `relate/` adds the ten OGC predicates, `relate` and `relate` with a pattern, for all 2D geometry types, with the same results as GEOS.

**Reference.** GEOS **3.15.1** (2026-11-23), commit `355bdf141fbe22ba87d80c8324fc23213bfe7bcd`. It is the [latest stable release](https://github.com/libgeos/geos/releases/tag/3.15.1) on 2026-12-19.

**Method.** One small engine follows the *decision rules* of RelateNG, with our own data layout and control flow:

1. Handle the cheap cases first: dimensions, envelopes, points.
2. Find the edge intersections and store each one as a flat record ("node section").
3. Sort the records by point. Evaluate each group of equal points as one node.
4. Raise cells in a 3×3 matrix. Stop as soon as the requested predicate is decided.

**Why this one.**
- It decides topology only around single points. It builds no topology graph, so invalid input does not break it ([Davis 2024](https://lin-ear-th-inking.blogspot.com/2024/05/jts-topological-relationships-next.html)).
- Matrix cells only rise. For finite input, the answer depends on the *set* of updates, not their order. Index choice, SIMD and threads therefore cannot change it.
- The arithmetic must be **the same as GEOS, not better than GEOS**. GEOS uses double-double numbers, which are not exact. A fully exact test would give different answers on near-degenerate input.

The library does not link GEOS. Only the tests do.

## 2. Zen C findings

This table is from the start of the work, with the older compiler (`b3f550e9` of `Zuhaitz-dev/zenc-lang`).

"Confirmed" means that zenc-geo uses the feature and its tests pass, or that `tests/probe.zc` shows it.

| Feature | Use here | Status |
|---|---|---|
| C interop (`include <geos_c.h>`, direct calls, callbacks) | Test oracle, libc | **Confirmed** (`geos.zc`) |
| Structs, raw pointers, `alloc_n`/`dealloc` | Flat arrays, reusable scratch memory | **Confirmed** (`overlay.zc`) |
| POSIX threads through `include <pthread.h>` | Batch calls | **Confirmed** (`join.zc`) |
| `test` blocks, `assert`, exit code = failed tests | Tests | **Confirmed** (`tests/`) |
| `--release` gives `-O3` | Benchmarks | **Confirmed** (`bench.zc`) |
| `//> cflags:` ([docs](https://docs.zenc-lang.org/)) | `-ffp-contract=off` | **Does not work** from an imported file: `zc` ignores it. The modules use `#pragma STDC FP_CONTRACT OFF` (clang) and `#pragma GCC optimize("fp-contract=off")` (gcc) instead, which is **confirmed** |
| Generics, `impl`, traits | Little use planned | **Confirmed** |
| [`comptime`](https://github.com/zenc-lang/docs/blob/main/reference/13-comptime.md) | Optional: generate the predicate rule table | **Confirmed** |
| [`std/simd.zc`](https://github.com/zenc-lang/docs/blob/main/std/simd.md) (`f64x2`, `f64x4`) | Filters on several segments | **Confirmed:** arithmetic, unaligned loads through `memcpy`, and masks. A mask needs an explicit type (`let m: i64x2 = a < b;`). Without it `zc` picks `int` and the C compiler stops |
| `std/thread.zc` (closures), `std/arena.zc` | Not planned; pthreads and scratch buffers suffice | **Confirmed** |
| `@thread_local` on a global | Error flag of the engine | **Does not work**: `zc` ignores it without a message. The first probe had one thread and did not show this. `relate/` declares the variable in raw C |
| Built-in atomics | Not planned; fixed block assignment is enough | Not found in a search of the lexer, parser, std and README |

**Update, 2026-12-19:** zenc-geo now uses the compiler from [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc). There, `@thread_local` on a global works, and `//> cflags:` in an imported file applies to the whole program. The problems below are corrected, but not #554 ([#685](https://github.com/zenc-lang-ce/zenc/issues/685) there). The table above and this list show the older compiler.

**Known compiler problems** (older compiler):
- [#555](https://github.com/Zuhaitz-dev/zenc-lang/issues/555): an untyped local set from a C function can get the wrong type. Rule: give every such local an explicit type. The API returns plain integers, not `Result<T>`.
- [#554](https://github.com/Zuhaitz-dev/zenc-lang/issues/554): the generic sort fails for structs. Reuse the sort approach in `native.zc`.
- [#557](https://github.com/Zuhaitz-dev/zenc-lang/issues/557): `include "x.h"` in an imported file resolves from the wrong folder. Keep `relate/` in `.zc` files only.
- [#556](https://github.com/Zuhaitz-dev/zenc-lang/issues/556) and [#558](https://github.com/Zuhaitz-dev/zenc-lang/issues/558) do not affect this work.
- The full type checker does not run in a normal build. `zc check` cannot replace it: it rejects correct code, such as the vector mask above.

## 3. Literature review

Reading depth: **F** = read the source text or code (in full or the relevant part), **S** = read through a summary, **A** = abstract or search excerpt only.

### GEOS 3.15.1 source (F)

| Topic | Finding | Effect on the design |
|---|---|---|
| [Engine](https://github.com/libgeos/geos/blob/3.15.1/src/geom/Geometry.cpp) | All unprepared predicates and `relate` use [RelateNG](https://github.com/libgeos/geos/blob/3.15.1/src/operation/relateng/RelateNG.cpp). One exception: `intersects` first uses a separate [rectangle path](https://github.com/libgeos/geos/blob/3.15.1/src/operation/predicate/RectangleIntersects.cpp) | Test `intersects`, `disjoint` and the matrix against each other |
| [Prepared polygons](https://github.com/libgeos/geos/blob/3.15.1/src/geom/prep/PreparedPolygon.cpp) | `intersects`, `contains`, `covers` use **older code**, not RelateNG | Prepared GEOS can differ from unprepared GEOS. Match the unprepared one |
| [Orientation](https://github.com/libgeos/geos/blob/3.15.1/src/algorithm/CGAlgorithmsDD.cpp) | Ozaki-type filter (3.3306690621773724e-16), then double-double. Only the third point is checked for NaN/Inf, and that raises an error | Repeat operation by operation |
| [Build flags](https://github.com/libgeos/geos/blob/3.15.1/CMakeLists.txt) | `-ffp-contract=off` for gcc and clang | We need the same flag |
| [Segment intersection](https://github.com/libgeos/geos/blob/3.15.1/include/geos/algorithm/LineIntersector.h) | Endpoint cases first. A proper crossing gets a *rounded* point, which becomes the node key | The rounded point must match to the last bit |
| [Boundary rule](https://github.com/libgeos/geos/blob/3.15.1/src/operation/relateng/LinearBoundary.cpp) | Mod-2 count of line ends | Sort the ends and count |
| [Predicate rules](https://github.com/libgeos/geos/blob/3.15.1/include/geos/operation/relateng/RelatePredicate.h) | Each predicate has flags that change *which* steps run (self-noding, exterior checks) | On invalid input a named predicate can differ from the matrix. Keep the flags |
| [Chain pairs](https://github.com/libgeos/geos/blob/3.15.1/include/geos/index/strtree/TemplateSTRtree.h) | An edge chain is never compared with itself. From the code, such pairs create no node | Index choice should be free. The tests confirm this |

**Open GEOS bugs in 3.15.1:**
- [#1594](https://github.com/libgeos/geos/issues/1594): crash or wrong matrix when a collection has an empty member of higher dimension.
- [#1596](https://github.com/libgeos/geos/issues/1596): wrong `covers`/`coveredBy` for a line against a collection of points and lines.
- [#1627](https://github.com/libgeos/geos/issues/1627): a self-crossing line is not equal to itself with one extra vertex.

### Papers

| Topic | Source | Use |
|---|---|---|
| Model | [Clementini, Di Felice, van Oosterom 1993](https://doi.org/10.1007/3-540-56869-7_16) (A); Egenhofer & Herring 1991, cited in it (A) | Origin of DE-9IM |
| Standard | OGC 06-103r4 (not readable from here); an [earlier edition](https://gis-lab.info/docs/ogc-sfa1-v1.pdf) (F, mod-2 rule only) | Definitions. GEOS is the judge |
| Robust predicates | [Shewchuk 1997](https://doi.org/10.1007/PL00009321) (S) | Exact method; used in tests to find cases where GEOS is not exact |
| Filters | [Ozaki et al. 2016](https://doi.org/10.1007/s10543-015-0574-9) (F, to section 3); [Bartels et al. 2023](https://arxiv.org/abs/2208.00497) (S) | The filter GEOS uses. Bartels shows that fused multiply-add changes signs |
| Segment intersection | [Chazelle & Edelsbrunner](https://www.cs.princeton.edu/~chazelle/pubs/IntersectLineSegments.pdf) (A); [Palazzi & Snoeyink 1993](https://www.cs.ubc.ca/sites/default/files/tr/1993/TR-93-32_0.pdf) (A) | Optimal sweeps; compared below |
| Point in polygon | [Hormann & Agathos 2001](https://doi.org/10.1016/S0925-7721(01)00012-8) (A) | Ray crossing is O(n) |
| Index | [STR packing, Leutenegger et al. 1997](https://ieeexplore.ieee.org/document/582015) (A) | Static packed tree |
| Relate performance | [Davis 2024](https://lin-ear-th-inking.blogspot.com/2024/05/relateng-performance.html) (S) | RelateNG is 9× to 32× faster than the old code for line and polygon pairs |
| Raster filters | [APRIL, VLDBJ 2025](https://arxiv.org/abs/2307.01716) (S); [Topology Joins, EDBT 2026](https://openproceedings.org/2026/conf/edbt/paper-19.pdf) (F, pages 1–3) | About 10× more throughput in large polygon joins |
| SIMD | [SIMD R-tree 2023](https://arxiv.org/abs/2309.16913) (A); [GEOS AVX-512 change #1568](https://github.com/libgeos/geos/issues/1568) (F, description) | Same-result vector filters are possible: uncertain lanes go to scalar code |
| Multicore | [Adaptive joins 2018](https://arxiv.org/abs/1802.09488) (A); [grid overlay 2015](https://cse.buffalo.edu/fwcg2015/assets/pdf/FWCG_2015_paper_17.pdf) (A) | Parallel work across pairs and cells |
| GPU | [RayJoin 2024](https://par.nsf.gov/servlets/purl/10514505) (A); [SedonaDB 0.4, 2026](https://sedona.apache.org/latest/blog/2026/06/26/sedonadb-04-gpu-accelerated-spatial-joins/) (S) | 4.9× to 9.7× on heavy joins, NVIDIA only |

### Candidate algorithms

n = total vertices, k = intersections.

| Candidate | Time | Robustness | Parallel | Simplicity | Fit with Zen C |
|---|---|---|---|---|---|
| Topology graph (old GEOS RelateOp) | O(n log n + k) with an index | Fails on some invalid input | Poor: shared graph | Low | Poor: many linked objects |
| **Point-local nodes (RelateNG rules)** | O(n log n + k log k) typical; O(n²) worst | **Good; same rules as GEOS** | **Good: independent records** | **Medium** | **Good: flat arrays and a sort** |
| Plane sweep | O(n log n + k log n) | Needs consistent order of rounded points | Poor: one sweep state | Low | Medium |
| Full overlay, then read the matrix | O(n log n + k) | Rounding can move edges | Medium | Low | Poor: large code |
| Dedicated code per predicate and type pair | Best for single cases | Rules repeated many times; easy to drift | Good | Low in total | Medium |
| Raster filter, then exact test | Linear in cells after setup | Needs an exact engine behind it | Very good | Medium | Good, but only for big joins |
| GPU ray tracing | Fast for big batches | Parity with our arithmetic is hard | Excellent | Low | Poor: needs NVIDIA |

**Choice:** point-local nodes. It is the only candidate that gives GEOS's answer on invalid and near-degenerate input by design, and it is also simple to store and to parallelize.

## 4. Architecture and design decisions

### 4.1 One engine, with early exit
One engine serves every predicate and `relate`. A predicate is a small rule: flags for which steps run, a "decided yet?" test, and a final matrix test. This gives early exit without ten copies of the topology rules.

Fast paths are allowed only where the answer is provably the same: dimension checks, envelope checks, point sets, and later the GEOS rectangle shortcut.

### 4.2 Geometry layout
One immutable `Geom` with flat arrays:

| Array | Content |
|---|---|
| `xs[]`, `ys[]` | All coordinates, x and y apart |
| `rings[]` | First vertex, vertex count, envelope, shell or hole |
| `elems[]` | Type, first ring, ring count, parent MultiPolygon, empty flag; in input order |
| header | Top type, dimension, envelope, flags that RelateNG reads from the nested structure |

- **SIMD:** x and y are contiguous, so one load gives several vertices.
- **Threads:** `Geom` is read-only, so threads share it without locks. Each thread has its own scratch memory.
- **Nested collections** are flattened. The few facts that RelateNG takes from nesting become flags.

### 4.3 Robustness
- Repeat the GEOS filter, double-double fallback, segment intersection and ring orientation, in the same operation order.
- Compile with `-ffp-contract=off`. Prove it: the disassembly must contain no fused multiply-add.
- Do not reuse `orient` from `minmax.h`. It has no filter and no fallback.
- The tests compare these functions with GEOS bit for bit.

### 4.4 Nodes
A node section is a fixed-size record: point, previous vertex, next vertex, element, ring, source. All records go into one array, sorted by point and then by the GEOS section order. This replaces the GEOS map of heap objects and gives the same order for any thread count.

One risk: GEOS sorts polygon corners by angle with an unstable sort. If two corners tie, its order is not defined, and GEOS gives different results on macOS and Linux. The reference is the Linux build; see `tests/parity/known.md`, decision 3.

### 4.5 Parallelism
| Level | Decision |
|---|---|
| Across a batch of pairs | **Yes.** Pairs are independent. Fixed blocks per thread, as in `join.zc`, which reached 26× on 48 vCPUs |
| SIMD inside a pair | **Yes**, for envelope, ray-crossing and orientation filters. Unsure lanes use the scalar code |
| Threads inside a pair | **No.** See section 6.5. Early exit usually ends the work first |
| GPU | **No.** The same bits as GEOS are not practical there |

**Serial limit:** one thread for each 10,000 units of work, where a pair costs 20 units plus its vertices (measured, section 6.4). Output slot *i* depends only on pair *i*, so results are the same for any thread count.

### 4.6 Public API
Every predicate returns `0`, `1` or `2` (error), as the GEOS C API does.

```
geom_point / geom_line / geom_polygon / geom_collection ...  -> Geom*, NULL on error
rel_intersects(a, b, scratch) -> int        // and the nine others
rel_relate(a, b, out9, scratch) -> int      // 9-character matrix
rel_relate_pattern(a, b, pattern, scratch) -> int
rel_prepare(a) -> Prepared*
rel_prepared_op(op, p, b, pattern, scratch) -> int
rel_batch(op, as, bs, n, pattern, out, matrices, threads)
rel_prepared_batch(op, p, bs, n, pattern, out, matrices, threads)
```

- **No `rel_error`:** an error has no text. Only `geom_done` gives a cause, in `g.err`.
- **Prepared geometry is justified:** one polygon against many points or tiles is the main use, and GEOS users expect it.
- **Not included:** WKT/WKB parsing in the library, other boundary rules, and distance tolerance. `relate/wkb.zc` reads WKB, for the point in polygon example.

## 5. Parity strategy

*This section is the plan of the first version. Since 2026-12-29 exact arithmetic is the judge ([`CLAUDE.md`](../CLAUDE.md), "Rules for `relate/`").*

**Compared:** ten booleans, the 9-character matrix, pattern results and errors, for (A,B) and (B,A). The reference is the **unprepared** GEOS 3.15.1 C API. The harness stops if the GEOS version is not 3.15.1.

**Test data**

| Source | Detail |
|---|---|
| GEOS XML suite at tag 3.15.1 | All relate, predicate, rectangle and invalid-input files, for example `validate/TestRelateAA` (107 cases), `TestRelateLL` (144), `TestRelatePL` (99) |
| JTS XML suite | Pinned at commit `2bedbab61d007fbeb0d61696fdc8cf50bf05edeb` |
| WKT in the GEOS `RelateNG*Test.cpp` files | Includes the robustness cases from past bug reports |
| Hand-written cases | Edge cases: empties, shared edges, holes, closed lines, mod-2, overlaps, repeated points, mixed collections, invalid input, NaN, infinity |
| Seeded fuzzing | Small integer grids (many contacts); shared edges; points moved by 1 to 4 units in the last place; map-size coordinates; random collections |

**Rules**
- The XML files supply *inputs*. The GEOS result is the judge. A GEOS result that differs from the XML text is listed.
- GEOS reads the text of a case. The harness then copies the geometry through the C API, so every coordinate keeps its bits. WKB is not used for this: it cannot tell `POINT EMPTY` from `POINT(NaN NaN)`.
- GEOS runs in a separate process. A crash becomes the result `CRASH`, and the run continues with the next case.
- Each run prints five counts: match, mismatch, explained, unsupported, GEOS-disagrees-with-itself.
- **Unsupported** means that the engine did not have the function yet. It is now 0.
- **Explained** needs a written entry in `tests/parity/known.md`, with the cause and the decision. No entry, no pass.
- Every mismatch is made smaller automatically, then kept forever as a test case.

**GEOS errors:** where GEOS returns an error, we return `2`. With NaN or infinity, whether GEOS reaches the error can depend on its search order. Such cases are reported one by one.

## 6. Development results

The work had these steps: the test system, the arithmetic, points, lines, polygons, mixed collections, speed, vector instructions and threads. Each step had to pass the tests of section 5 before the next step started.

### 6.1 Complete engine

- The pair order is not free. After overflow (coordinates near 1e155), the contact point of two edges of one geometry depends on their order. With infinity, an error can come before or after a hit. So the edges go through an STR tree with the node order of GEOS (`relate/index.zc`), and the sort repeats `std::sort` of libstdc++ (`relate/sort.zc`).
- With NaN, GEOS depends on the shape of a `std::set`. `relate/nanset.zc` repeats it. It runs only for input that is not finite.
- Result: 0 mismatches in 80,000,000 finite and 40,000,000 non-finite pairs on Linux, and in the test files.

### 6.2 Speed and prepared geometry

- The gain comes from less work. Contacts inside one geometry count only at a point that is also a node of the other geometry. So the engine looks for them only there, and where a geometry crosses itself.
- This is safe only if the order of the edges cannot change a result. If a coordinate is not 0 and not from 1e-50 to 1e50, or if rounding moves a contact out of the box of an edge, the engine starts again in the order of GEOS.
- For a ray, horizontal slabs are faster than the tree.
- Each random test runs two times, with and without a prepared geometry. `--big` makes geometries with 30 to 179 vertices for each ring.
- Result: 0 mismatches in 80,000,000 random pairs, 16,000,000 with NaN and infinity, 2,000,000 large ones, and the test files.

### 6.3 Vector instructions

- Only the ray count for a ring with more than 64 vertices uses vector instructions. The code is a plain loop over 16 edges that the compiler vectorizes. A block with an unsure edge uses the scalar code. On x86-64 Linux with gcc, the program selects AVX2 when it starts.
- One point in one polygon is 1.2 to 1.4 times as fast with 100 vertices, 1.5 to 1.8 with 1,000, and 1.8 to 2.1 with 10,000. `intersects` with a small polygon gains 7 % to 16 % from 100 vertices. The other groups do not change.
- Vector code for the slabs of a prepared geometry was removed. It was 1.4 times as fast with 10,000 vertices, but 6 % to 26 % slower with 1,000.
- A ring with 64 vertices or fewer, and the scalar code of a block, use a step that tests the height first: if the two ends of an edge are on the same side of the height of the point, the edge does not cross the ray. The result is the same as that of the GEOS order only for finite values, so a geometry or a point with NaN or infinity keeps the GEOS order. One point in one polygon with 20 to 100 vertices is up to 20 % faster; the gain changes with the machine. Section [5.12 of benchmarks.md](benchmarks.md#512-spatial-predicates-the-algorithm-makes-the-difference-not-the-language) has the times, also for one group that is slower on one machine.
- Result: 0 mismatches in the same tests as in 6.2. The height-first step has its own run: 0 mismatches in 6,050,000 random pairs on three Linux machines (arm64 and x86-64), and in the test files.

### 6.4 Batch calls with threads

- The size of a block comes from the work in a pair, because 64 large pairs in one block leave most threads without work.
- The thread test found an error: all threads shared the error flag of the engine, because the older compiler ignored `@thread_local` on a global without a message. Programs with one thread were correct.
- Serial limit, measured on xeon96: with 20,000 units of work, 2 threads are 1.4 to 1.8 times as fast as 1. With 5,000 units, they are slower.
- The batch gives the same bytes as single calls for 1, 2, 3, 8, 64 and 200 threads, also with errors (100,000 pairs). The thread sanitizers of clang and gcc report nothing.
- Result: 0 mismatches in 20,000,000 random pairs, 4,000,000 with NaN and infinity, 500,000 large ones, and the test files.

### 6.5 No threads inside one pair

The parts that can be split are the search for contacts and the work at each node. Their share of the time gives the best possible gain with 8 threads, without any cost for threads (Mac, `relate`, two overlapping polygons):

| Polygon | Vertices | Time | Build edges and tree | Contacts | Sort | Nodes | Best gain |
|---|--:|--:|--:|--:|--:|--:|--:|
| Smooth outline, 12 sections | 10,000 | 0.18 ms | 80 % | 13 % | 0 % | 0 % | ×1.13 |
| Smooth outline, 12 sections | 100,000 | 1.3 ms | 90 % | 2 % | 0 % | 0 % | ×1.01 |
| Smooth outline, 12 sections | 1,000,000 | 12.7 ms | 91 % | 0 % | 0 % | 0 % | ×1.00 |
| Random star, 508,188 sections | 10,000 | 103 ms | 1 % | 44 % | 35 % | 20 % | ×2.27 |
| Random star, 49,913,728 sections | 100,000 | 11.9 s | 0 % | 39 % | 44 % | 17 % | ×1.97 |

- A smooth outline is nearer to real data, and it cannot reach the limit of 2. The star with 10,000 vertices passes 2 only in theory.
- `intersects` and `contains` on these pairs stop before the edge step, so threads cannot help.
- No threaded version was written. A parallel build of the edge list and a parallel sort were not examined. A prepared geometry or a batch uses the same processors better.

The times are in sections [5.12](benchmarks.md#512-spatial-predicates-the-algorithm-makes-the-difference-not-the-language) and [5.13](benchmarks.md#513-batch-calls-scale-over-threads) of `benchmarks.md`.

## 7. Risks and decisions

### Risks

| Risk | Response |
|---|---|
| **License.** GEOS is LGPL-2.1, and the same arithmetic and node rules can count as a derived work | JTS, the origin of this algorithm, also offers a [BSD-style license (EDL)](https://github.com/locationtech/jts/blob/master/LICENSES.md). Write from the JTS source, keep its notice, and use GEOS to check behavior. This is not legal advice |
| Bit differences between compilers or processors | Bit tests on arm64 and x86, gcc and clang, before topology |
| GEOS contradicts itself (rectangle, prepared, predicate against matrix) | Separate count in every run; the unprepared call is the reference |
| Errors that depend on the GEOS search order | Listed one by one; never removed from the tests |
| `zc` is young and has open bugs | Simple language features only; explicit types |

### Decisions

1. **GEOS errors (changed on 2026-12-29).** For valid shapes with finite coordinates, `relate/` gives the exact answer, also where GEOS 3.15.1 is wrong or stops the process. `run.sh --exact` is the judge. Before that date it gave the wrong answers of GEOS too ([#1594](https://github.com/libgeos/geos/issues/1594), [#1596](https://github.com/libgeos/geos/issues/1596), [#1627](https://github.com/libgeos/geos/issues/1627)), so that the parity is exact. Invalid shapes, NaN and infinity have no exact answer, and must not stop the process.
2. **License.** The code follows the JTS source under the EDL. [`relate/LICENSE-JTS.txt`](../relate/LICENSE-JTS.txt) has the notice.
3. **Reference.** Where prepared and unprepared GEOS give different results, the unprepared result is the reference.

[`tests/parity/known.md`](../tests/parity/known.md) has the details.

### Not verified
- The OGC 06-103r4 text could not be read. Papers marked A or S were not read in full.
- The GEOS version of each machine is checked by the harness at each start.
