# Known GEOS cases and decisions

Exact arithmetic is the judge of `relate/` (`run.sh --exact`). For a valid pair with finite coordinates, a result that is not exact is an
error here, also if GEOS gives the same one. A result that differs from GEOS 3.15.1 is correct if the judge agrees with it.

## Where GEOS 3.15.1 is wrong

The judge found wrong answers of GEOS in 3,578 of 39,180 random valid pairs. All of them are correct in `relate/` now. `cases/hand.txt` has an example of each cause.

| Cause | Example |
|---|---|
| Extreme coordinates (above 1e100 or below 1e-100): products overflow or underflow | 3,087 of the pairs |
| The rounded crossing point of two edges is at a vertex, or not at the vertex where it must be ([#1627](https://github.com/libgeos/geos/issues/1627)) | Edges that almost touch |
| A closed line, or a line end outside, hides the end of a later line | `MULTILINESTRING ((4 4, 2 4, 2 0, 4 4), (4 0, 3 0, 1 0))`, `POINT (6 4)` |
| An empty member gives its dimension to a collection ([#1594](https://github.com/libgeos/geos/issues/1594)). GEOS can also stop the process | `POINT EMPTY`, `GEOMETRYCOLLECTION (LINESTRING EMPTY, POINT (1 1))` |
| A line that ends at a point of the other collection ([#1596](https://github.com/libgeos/geos/issues/1596)) | `LINESTRING (0 0, 5 5, 10 0)` with points at its ends |
| A collection with a point outside the area of the other shape, or with polygons that overlap or touch | See `cases/hand.txt` |

## Decisions

| # | Case | What we do | Decided |
|---|---|---|---|
| 1 | Wrong answers of GEOS | Give the exact answer. Before, `relate/` copied them | 2026-12-29 |
| 2 | Invalid shapes, NaN and infinity | There is no exact answer. The method is that of JTS, and the process must not stop | 2026-12-29 |
| 3 | Equal items in a `std::sort` of GEOS | For NaN and infinity, `relate/sort.zc` repeats the steps of libstdc++. For finite input no result depends on the order | 2026-12-19, changed 2026-12-29 |

The rest of this section is about the comparison of the earlier code with GEOS.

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
- "extreme and valid": with extreme coordinates, GEOS calls some valid geometries invalid. `rel_repair` does not change them.
- "OutOfRange": `rel_repair` refuses invalid geometries with extreme coordinates.

## Inputs left out

- Seven test files in the GEOS and JTS suites have more than 250,000 characters of WKT. They test overlay speed. `xml2cases.py` prints their names.
- Curve types (`CIRCULARSTRING`, `CURVEPOLYGON` and others) are out of scope.

A malformed DE-9IM pattern always returns REL_ERROR, even when the envelopes
are disjoint. GEOS sometimes answers the short pattern `T*F` before it checks
the length. The GEOS comparison counts only this specific boolean/error
difference as explained. The exact judge requires the error.
