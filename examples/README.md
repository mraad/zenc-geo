# Examples

Six small programs that show how to use zenc-geo. The shapes are simple, so you can calculate most answers by hand.

| You want to | Program | Module |
|---|---|---|
| Measure a polygon | [`measure.zc`](measure.zc) | `native.zc` |
| Get the common area of two polygons | [`intersection.zc`](intersection.zc) | `overlay.zc` |
| Make a zone around a polygon, or shrink it | [`buffer_zone.zc`](buffer_zone.zc) | `buffer.zc` |
| Know how two geometries relate | [`predicates.zc`](predicates.zc) | `relate/relate.zc` |
| Compare one geometry with many | [`geofence.zc`](geofence.zc) | `relate/batch.zc` |
| Use GEOS, for shapes that the native code does not accept | [`geos_wkt.zc`](geos_wkt.zc) | `geos.zc` |

## Run

Run the commands in the `zenc-geo` directory. Section 12 of the [README](../README.md) tells how to install `zc` and GEOS.

```sh
mkdir -p target
../zenc/zc run examples/measure.zc -q -o target/measure
```

Only `geos_wkt.zc` needs GEOS:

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

## Use a module in your program

Import it with the path from your file:

```zc
import "../zenc-geo/relate/relate.zc"
```

- Make one scratch memory for each thread, and use it again for all calls.
- Do not import `relate/` together with `overlay.zc` or `buffer.zc`. They use the same names, and `zc` stops with an error.
