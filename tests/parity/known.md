# Known GEOS cases and decisions

The reference is the unprepared C API of GEOS 3.15.1 on Linux, built with gcc (see decision 3). A result that differs from GEOS is a
mismatch, unless a decision in this file covers it.

## Decisions

| # | Case | What GEOS 3.15.1 does | What we do | Decided |
|---|---|---|---|---|
| 1 | [#1594](https://github.com/libgeos/geos/issues/1594): an empty geometry against a collection with an empty line or polygon and a point, for example `POINT EMPTY` and `GEOMETRYCOLLECTION (LINESTRING EMPTY, POINT (1 1))` | `relate` and some patterns stop the process (signal 11) | Return an error. The harness counts it as "explained" | 2026-12-19 |
| 2 | #1594 (wrong answers), [#1596](https://github.com/libgeos/geos/issues/1596), [#1627](https://github.com/libgeos/geos/issues/1627) | Returns a wrong answer | Return the same answer. The harness needs no exception | 2026-12-19 |
| 3 | Equal items in a `std::sort` of GEOS: edges in the spatial index (`TemplateSTRtree`), and corners of an invalid polygon in the same direction at one node (`PolygonNodeConverter`) | The order of equal items is not defined, so the Mac (libc++) and Linux (libstdc++) give different results: 118 of 1,000,000 random pairs (seed 5) | Match Linux: `relate/sort.zc` repeats the steps of libstdc++. Run fuzzing on Linux | 2026-12-19, cause corrected 2026-12-24 |

On the Mac, fuzzing against the Mac build of GEOS therefore shows about 7 differences in 1,000,000 results (more with NaN). `farm.sh` runs the same cases on Linux, where there are none.

### The cause of the differences on the Mac

A test on 2026-12-24 built GEOS 3.15.1 on the Mac with clang, and changed one `std::sort` at a time to the steps of libstdc++. The table gives the mismatches with seed 5.

| Sort with the steps of libstdc++ | 1,000,000 pairs | 20,000 pairs, `--big` |
|---|---|---|
| None | 277 | 8 |
| Spatial index (`TemplateSTRtree`, `SimpleSTRtree`) | 0 | 3 |
| Polygon corners (`PolygonNodeConverter`) | 277 | 5 |
| Node sections (`NodeSections`) | 277 | 8 |
| Interval index (`SortedPackedIntervalRTree`) | 277 | 8 |
| All of these | 0 | 0 |

- The 277 mismatches are in 118 pairs. All of these pairs have very large coordinates (near 1e155) or very small coordinates (near 1e-170). After overflow, the contact point of two edges depends on their order, and the index gives this order. Underflow is the probable cause for the small coordinates.
- With `--nonfinite` (200,000 pairs), the Mac shows 1,063 mismatches, and 1,034 when all these sorts are changed. When g++ and libstdc++ build GEOS on the Mac, there are 0. The probable cause is the order in `std::set` or `std::map` with NaN, but no test isolated it.
- When g++ and libstdc++ build GEOS on the Mac, the other two runs also have 0 mismatches.

## GEOS results that contradict each other

The harness counts these as `geos-self`. They need no decision: we match each call by itself.

- A point with a NaN coordinate: `disjoint` and the matrix disagree.
- `relateng/RelateNGRobustnessTest` case 20: the matrix of (B, A) is not the transpose of the matrix of (A, B).
- Invalid polygons: a named predicate can disagree with the matrix, because the two do different steps.

## Repair

`rel_repair` has the rules of the "structure" method of `GEOSMakeValid`, but not its wrong results. If the areas are different, `../blood-geo/parity/repair.c` counts how many times each ring goes around a point in the difference. Decision: these are not mismatches. `repair.sh` counts them.

- "areas where GEOS is wrong": GEOS loses a part of an invalid area, or adds one.
- "holes on a spike": a hole meets its shell only where one of them has no width, or less than the rounding. The rounding decides if the hole is outside its shell, and then it becomes a polygon. GEOS and `rel_repair` round differently.
- "with a line": in a collection, GEOS sometimes leaves a line in an area that has a part without a width.
- "without an answer of GEOS": GEOS gives an error.
- "OutOfRange": `rel_repair` refuses invalid geometries with extreme coordinates.

## Inputs left out

- Seven test files in the GEOS and JTS suites have more than 250,000 characters of WKT. They test overlay speed. `xml2cases.py` prints their names.
- Curve types (`CIRCULARSTRING`, `CURVEPOLYGON` and others) are out of scope.
