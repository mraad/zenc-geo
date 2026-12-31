# Examples

Six small programs show how to use zenc-geo. The shapes are simple, so you can calculate most answers by hand. A seventh program does a point in polygon analysis of real data ([section 7](#7-point-in-polygon-on-real-data)).

| You want to | Program | Module |
|---|---|---|
| Measure a polygon | [`measure.zc`](measure.zc) | `native.zc` |
| Get the common area of two polygons | [`intersection.zc`](intersection.zc) | `overlay.zc` |
| Make a zone around a polygon, or shrink it | [`buffer_zone.zc`](buffer_zone.zc) | `buffer.zc` |
| Know how two geometries relate | [`predicates.zc`](predicates.zc) | `relate/relate.zc` |
| Compare one geometry with many | [`geofence.zc`](geofence.zc) | `relate/batch.zc` |
| Use GEOS, for shapes that the native code does not accept | [`geos_wkt.zc`](geos_wkt.zc) | `geos.zc` |
| Find the polygon of each point, for many polygons and points | [`pip/pip.zc`](pip/pip.zc) | `relate/pairs.zc`, `relate/ingest.zc` |

## Run

Run the commands in the `zenc-geo` directory. [`docs/setup.md`](../docs/setup.md) tells how to install `zc` and GEOS.

```sh
mkdir -p target
../zenc/zc run examples/measure.zc -q -o target/measure
```

`geos_wkt.zc` needs GEOS, and `pip/pip.zc` also (section 7):

```sh
../zenc/zc run examples/geos_wkt.zc -q -o target/geos_wkt $(geos-config --cflags) $(geos-config --clibs)
```

To run all programs and compare them with [`expected.txt`](expected.txt), use `tests/test_examples.sh`.

## 1. Measure a polygon

The lot has the shape of an L. It comes as WKB, the binary format that PostGIS gives.

```text
30 +----+
   |    |
   |    |
10 |    +----+
   |         |
 0 +---------+
   0   10   20
```

- The area is 20 × 10 + 10 × 20 = 400.
- The hull also has the triangle between the two arms: 400 + 100 = 500.
- The point (15, 20) is in the notch. It is in the hull, but not in the lot.
- With only half of the bytes, `parse_polygon` gives an error.

Output:

```text
area     400.0
centroid 7.5 12.5
hull     500.0
(5, 25)  true
(15, 20) false
error    invalid WKB polygon length
```

For a point exactly on an edge, `contains` can give true or false. If this is important, use `relate/`.

## 2. Intersect two polygons

`intersect(a, b, s)` gives the relation of `a` to `b` and the common area. The field is a 4 × 4 square.

| Shape | Position | Result |
|---|---|---|
| flood | Covers a part of the field, 2 × 2 | overlaps, area 4 |
| shed | Inside the field, 1 × 1 | contains, area 1 |
| road | Shares the right edge | touches, area 0 |
| copy | The field, moved 2 to the right | error |

Output:

```text
flood: overlaps, area 4.0
    4.0 3.0
    2.0 3.0
    2.0 1.0
    4.0 1.0
shed: contains, area 1.0
road: touches, area 0.0
copy: error: degenerate overlay: boundaries meet at a vertex or edge
```

The four lines after `flood` are the points of the common ring. The ring is in the scratch memory until the next call.

The last line is not a fault in the program. Two edges of `copy` lie on edges of the field, and the interiors also meet. `intersect` gives an error for such input, and not a wrong area. Use GEOS for it.

## 3. Grow and shrink a polygon

`buffer_polygon(g, distance, s)` moves the boundary out for a positive distance, and in for a negative distance.

```text
10 +----+         +----+
   |    |         |    |
 6 |    +---------+    |
 4 |    +---------+    |
   |    |         |    |
 0 +----+         +----+
   0   10        20   30
```

| Distance | Result |
|---|---|
| 1 | One ring with round corners |
| −2 | The corridor is only 2 wide, so it goes away. Two rings stay |
| −6 | The rooms are only 10 wide, so nothing stays. This is not an error |
| 0 | An error |

Output:

```text
building: area 220.00
1.0: area 318.24, rings 1
    ring 0: 76 vertices
-2.0: area 72.37, rings 2
    ring 0: 11 vertices
    ring 1: 11 vertices
-6.0: area 0.00, rings 0
0.0: error: buffer distance must be finite and not zero
```

At −2, each room is 6 × 6 and has a small bulge at the door, so the area is a little more than 72. GEOS gives the same areas.

## 4. Compare geometries

The park is a 10 × 10 square with a lake, a hole of 2 × 2. A `Geom` can be each 2D type, also with holes, empty or invalid.

Output:

```text
tree: 0F2FF1FF2 contains covers
duck: FF2FF10F2 disjoint
shore: FF2101FF2 covers touches
path: 1F20F1102 crosses
plot: FF2F11212 touches
plot: next to the park
open ring: a ring is not closed
bow tie: valid 0, repaired: valid 1, 2 polygons
```

The 9 characters are the DE-9IM matrix. Read them as three rows: the interior, boundary and exterior of the park. The columns are the same parts of the other geometry. Each character is the dimension of the common part: `0` for points, `1` for lines, `2` for an area, and `F` for nothing.

For the path, `1F20F1102`:

| Park | Interior of path | Boundary of path (its ends) | Exterior of path |
|---|:-:|:-:|:-:|
| **Interior** | 1: a line in the park | F | 2 |
| **Boundary** | 0: two points | F | 1 |
| **Exterior** | 1: a line outside | 0: the two ends | 2 |

- **The duck is disjoint.** It is in the lake, and a hole is not part of the polygon.
- **The shore is covered, but not contained.** It lies only on the boundary. `contains` needs a common point in the two interiors. If a point on the edge must count, use `covers`.
- **A pattern makes a new predicate.** `F***1****` means: the interiors do not meet, and the boundaries share a line.
- **Each call gives 1, 0 or 2.** 2 is an error, so compare the result with `REL_TRUE`. Do not use it as a bool.

## 5. Compare one geometry with many

The zone is an L that covers three quarters of a 100 × 100 grid. Thus it contains 7,500 of the 10,000 cell centers.

Output:

```text
first position: 1
inside 7500, outside 2500, errors 0
```

1. `rel_prepare` makes an index of the zone. Threads can share it.
2. `rel_prepared_op` compares one geometry. Each thread needs its own scratch memory.
3. `rel_prepared_batch` compares all. It makes the threads and their scratch memory. `out[i]` is the result for geometry `i`, for each number of threads.

Free the prepared geometry before the zone. If each pair has a different first geometry, use `rel_batch`.

## 6. Use GEOS

The program does the first intersection of example 2 with GEOS.

Output:

```text
area 4.0
POLYGON ((2 1, 2 3, 4 3, 4 1, 2 1))
error: ParseException: Expected word but encountered end of stream
```

- `geos.zc` has wrappers for the usual functions. For others, such as `GEOSNormalize_r`, call the C API directly.
- A wrapper that makes a geometry returns `NULL` on an error. `geos_lasterr()` then has the message.
- Destroy each geometry that you make, and then call `geos_finish`.

## 7. Point in polygon on real data

[`pip/pip.zc`](pip/pip.zc) finds the zone of each point. Then GEOS does the same work, and the program compares the two results.

The measured data has 27,742 time zone polygons with 418 time zone names, and 10,000 random longitude and latitude points. A polygon can have holes and up to 34,622 vertices. The data is not in this repository. A small sample with 3 zones and 7 points is in [`pip/sample`](pip/sample).

### Run the sample

```sh
mkdir -p target
../zenc/zc build examples/pip/pip.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o target/pip
target/pip examples/pip/sample target/result.csv
```

Output:

```text
zones 3, points 7
in a zone 5, outside 2, in more than one zone 1
different from GEOS 0, different from the label 0
```

The time goes to standard error. `target/result.csv` has one row for each point:

```text
point,lon,lat,zones,zone,name
1,2,2,1,1,West
2,5,5,1,2,Lake
3,15,5,1,3,East
4,25,5,1,3,East
5,22,5,0,,
6,5,20,0,,
7,10,5,2,1,West
```

- **Point 2 is in Lake, not in West.** Lake fills a hole of West.
- **Point 4 is on the second part of East.** East is a MultiPolygon.
- **Point 5 is between the two parts of East.** It is in the box of East, but not in East.
- **Point 7 is on the common edge of West and East.** The column `zones` is 2. The columns `zone` and `name` show the first zone.

### Use your data

1. Install [DuckDB](https://duckdb.org).
2. Make the two input files from GeoParquet. Give the polygons, the points and the output directory:

   ```sh
   examples/pip/export.sh Polygons.parquet Points.parquet data/pip
   ```

   The script takes each point whose `OBJECTID` is a multiple of 500. To change this, add a number at the end: `1` takes all points. If your columns have other names, change the two queries in the script.

3. Run the program:

   ```sh
   target/pip data/pip data/pip/result.csv
   ```

4. Make sure that the exit status is 0. The exit status is 1 if GEOS gives a different zone for a point.

You can also make the files with a different tool. The first line is a header. Each row has three columns:

| File | Columns |
|---|---|
| `zones.csv` | Zone id, name, WKB as hexadecimal text |
| `points.csv` | Point id, label, WKB as hexadecimal text |

The label is the zone id from a different program, or empty. Here, it is the polygon that ArcGIS found (`POLY_OID`). WKB keeps all bits of the coordinates, so zenc-geo and GEOS read the same numbers.

### Results

Time zone data, commit `2b23e31a` of `zc`, GEOS 3.15.1, on the Mac (2026-12-20):

| Points | In a zone | Outside | In more than one zone | Different from GEOS | Different from ArcGIS | zenc-geo (ms) |
|---|--:|--:|--:|--:|--:|--:|
| 10,000 (each 500th point) | 3,449 | 6,551 | 0 | **0** | **0** | 97 |
| 1,000,000 (each 5th point) | 343,180 | 656,820 | 0 | **0** | **0** | 361 |
| 20,000 vertices of the polygons | 20,000 | 0 | 4,673 | **0** | No label | 126 |

These times are from before the faster index. All 5,000,000 points, on the DGX Spark (Cortex-X925 cores, Linux, gcc 16.2, 2026-12-29), in ms:

| | 1 thread | 10 threads | 20 threads |
|---|--:|--:|--:|
| zenc-geo, `rel_join` | 724 | 165 | 149 |
| zenc-geo, one zone at a time, `rel_prepared_batch` | 792 | 664 | 693 |
| zenc-geo 0.3.0, with the index of GEOS | 1,638 | 1,144 | 1,166 |
| GEOS, the method of `rel_join`, coordinates | 1,162 | 725 | 721 |
| GEOS, one zone at a time, coordinates | 1,146 | 863 | 904 |

All of them give the same zones. "Coordinates" is `GEOSPreparedIntersectsXY`, the fastest call of GEOS for points. GEOS makes its index on one thread, and this takes about 670 ms. The search and the comparisons take about 50 ms on 10 threads in both: the difference is the index. The number of threads is an argument in these programs, and the times are the medians of 3 to 7 runs.

- Most points are in an ocean, and the polygons cover only land.
- The third row is the most difficult case: each point is exactly on a boundary. 4,673 of them are on the boundary of more than one polygon.
- The time includes the two indexes and all comparisons, but not the time to read the files. It is from one run, or the median of three runs for 10,000 points. Other programs used the Mac at the same time.
- Do not compare this time with the total time of the program. The GEOS part does not use prepared geometries, because the normal GEOS functions are the reference of this project.

### How it works

1. `ingest_wkb` uses the [strict policy](../docs/how-it-works.md#geometry-ingestion). It checks the WKB budgets, finite coordinates and topology before the join. A self-intersecting zone fails the row without replacing an existing output file.
2. `rel_join` (`relate/pairs.zc`) gives the pairs of a zone and a point in it. It makes an index of the points, and an index of the edges of each zone.

```zc
let r = rel_join(REL_INTERSECTS, zones, nzones, points, npoints, 8);
for i in 0..r.n { printf("zone %zu, point %zu\n", r.pairs[i].a, r.pairs[i].b); }
pairs_free(r);
```

- **The threads take the zones one by one.** The points of a very large zone are divided over all threads: here, more than a quarter of all pairs are from one zone.
- **`r.errors` is the number of pairs without an answer.** NaN or infinity in a geometry can cause this. `r.bad` is the first of these pairs. `REL_DISJOINT`, `REL_RELATE` and `REL_PATTERN` are not possible here: each pair is an error.
- **Use `REL_INTERSECTS` if a point on the boundary must count.** `REL_CONTAINS` does not count it. With `REL_CONTAINS`, the 20,000 vertices are in no zone.
- **The coordinates are on a plane.** An edge is a straight line in degrees, as in GEOS. If a polygon crosses longitude 180, cut it there first. The time zone polygons are already cut.

## Use a module in your program

Import it with the path from your file:

```zc
import "../zenc-geo/relate/relate.zc"
```

- Make one scratch memory for each thread, and use it again for all calls.
- One program can import `relate/`, `overlay.zc` and `buffer.zc`.

### Stream a point file safely

Run `target/pip data/pip target/checked.csv`. Omit the last argument for
a comparison without a result file. Use the exact headers `id,name,wkb`
and `id,label,wkb`. Each record occupies one line. The ID is unquoted,
nonempty and at most 256 bytes. The middle field is copied as supplied.
Input geometries must be finite. Zones are polygons or multipolygons.
Points must contain one coordinate.

The zone table stays in memory. It accepts up to one million rows and
512 MiB of row text. Each zone has at most 16 MiB of binary WKB, 65,536
elements, 65,536 rings, one million vertices and depth two. The zone
line limit is 33,558,528 bytes. A point row has at most 4,096 bytes.
Process up to 65,536 points per batch. Limit a join to 4,194,304 possible
pairs by splitting the zones. Keep zone order across blocks.

The result must be separate from both inputs. Hard links to inputs,
symbolic links and special output files are refused. A temporary file
in the destination directory replaces the result only after all batches
agree with GEOS and the output closes successfully. A new file has mode
0600. Replacement preserves the nine permission bits. An invalid row or
failed comparison leaves an existing result unchanged. Label differences
are reported separately. Atomic rename does not guarantee crash durability.
