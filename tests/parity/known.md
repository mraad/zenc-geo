# Known GEOS cases and decisions

The reference is the unprepared C API of GEOS 3.15.1 on Linux, built with gcc (see decision 3). A result that differs from GEOS is a
mismatch, unless a decision in this file covers it.

## Decisions

| # | Case | What GEOS 3.15.1 does | What we do | Decided |
|---|---|---|---|---|
| 1 | [#1594](https://github.com/libgeos/geos/issues/1594): an empty geometry against a collection with an empty line or polygon and a point, for example `POINT EMPTY` and `GEOMETRYCOLLECTION (LINESTRING EMPTY, POINT (1 1))` | `relate` and some patterns stop the process (signal 11) | Return an error. The harness counts it as "explained" | PLAN.md, question 1, approved 2026-12-19 |
| 2 | #1594 (wrong answers), [#1596](https://github.com/libgeos/geos/issues/1596), [#1627](https://github.com/libgeos/geos/issues/1627) | Returns a wrong answer | Return the same answer. The harness needs no exception | PLAN.md, question 1, approved 2026-12-19 |
| 3 | Invalid polygons with two corners in the same direction at one node | `PolygonNodeConverter` sorts the corners with `std::sort`. For equal angles the order is not defined, so the Mac (libc++) and Linux (libstdc++) give different results: 21 of 200,000 random pairs (seed 5) | Match Linux. For up to 16 corners libstdc++ uses an insertion sort, which is easy to repeat. Run fuzzing on Linux | **Proposed**, waits for an answer |

On the Mac, fuzzing against the Mac build of GEOS therefore shows about 7 differences in 1,000,000 results (more with NaN). `farm.sh` runs the same cases on Linux, where there are none.

## GEOS results that contradict each other

The harness counts these as `geos-self`. They need no decision: we match each call by itself.

- A point with a NaN coordinate: `disjoint` and the matrix disagree.
- `relateng/RelateNGRobustnessTest` case 20: the matrix of (B, A) is not the transpose of the matrix of (A, B).
- Invalid polygons: a named predicate can disagree with the matrix, because the two do different steps.

## Inputs left out

- Seven test files in the GEOS and JTS suites have more than 250,000 characters of WKT. They test overlay speed. `xml2cases.py` prints their names.
- Curve types (`CIRCULARSTRING`, `CURVEPOLYGON` and others) are out of scope.
