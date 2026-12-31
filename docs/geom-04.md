# General geometry results for 0.4.0

The port follows blood-geo 0.5.3 through 0.5.9 at 2550426. The comparison uses
BloodGeo b84ff54, Blood 0.0.28 for both Blood implementations, and GEOS 3.15.1.
The Mac used Zen C 7b51fc32 with the local compiler fixes. The GB10 used
071746b2 with the repository compiler patch and gcc 16.2 in Linux.
These are single-thread CPU measurements.

## Median milliseconds per batch

Each row covers 96 time-zone polygons, 67,257 coordinates in total. The
[CSV](../results-geom.csv) also gives minimum times, checksums, the native
baseline, line length, perimeter, radius, nearest points and four predicates.

| CPU | Operation | Zen C Geom | blood-geo | BloodGeo | GEOS |
|---|---|---:|---:|---:|---:|
| M4 Max | Area | 0.173 | 0.167 | 0.104 | 0.047 |
| M4 Max | Centroid | 0.233 | 0.246 | 0.205 | 0.255 |
| M4 Max | Hull | 1.821 | 2.031 | 3.068 | 4.193 |
| M4 Max | Distance | 4.615 | 0.594 | 0.341 | 0.271 |
| GB10 | Area | 0.382 | 0.178 | 0.098 | 0.035 |
| GB10 | Centroid | 0.247 | 0.238 | 0.292 | 0.448 |
| GB10 | Hull | 1.732 | 1.965 | 3.152 | 4.329 |
| GB10 | Distance | 4.353 | 0.566 | 0.404 | 0.295 |

Time excludes construction and verification. Each function runs twice to warm up
and 15 times for measurement. Short line length batches run 128 times per sample
to resolve sub-microsecond times. The table reports batch times. Native hull
returns an area. General hull constructs a geometry. Their checksums and work
differ. Length uses a line spanning the box. Distance, nearest and dwithin
use a point one quarter of the box width east of its right edge at mid-height.
The radius is 0.5 coordinate units. Geom compares all surviving candidates as
exact fractions, including for distance. This costs about 8 times the blood-geo
distance time on this workload. The same binary includes inputs, scratch, native
and GEOS objects. Its peak resident memory was 13,008,896 bytes on the Mac
and 13,368 KiB on the GB10.

## Checks and limits

- On each CPU, all 96 areas and 192 centroid ordinates matched independently
  rounded integer results. The estimates certified 91 areas. For centroid the
  quick pass certified 56, the split pass 38, and two needed fallback.
- Hull equality, distance, nearest separation, threshold, length and perimeter
  were checked per case against GEOS. A separate rational judge checked 500
  seeded cases, including exhaustive candidate comparisons and exact threshold
  decisions. The returned distance uses a floating-point square root.
- The four predicate rows each cover 576 pairs from the same binary data.
  The Blood and GEOS predicate rows come from the earlier comparison.
  Geom matched all 2,304 GEOS answers per CPU. BloodGeo missed 174 of 325
  crossings. Its crossing time measures different answers. The generator
  checks [each missed pair](../tests/parity/cases/crossings.csv) for strict
  boundary crossings with integer determinants. The notch regression runs
  without the external corpus.
- On the Mac the exact suite judged 4,453 valid pairs. Random seed 5 judged
  26,358 valid pairs out of 40,000 generated. Neither run found an error.
  The self-test, one million primitives and 60,000 repair cases passed.
  The full GEOS suite and million-pair fuzz comparison still exit nonzero.
  The suite has 744 differing answers and fuzz has 689,234, the same totals
  as c600d59 after separating 552 and 543,474 short-pattern differences.
  Equal counts do not establish that every disagreement is understood.
  See [the known differences](../tests/parity/known.md).

## Repeat the comparison

Start from this repository with the sibling blood-geo checkout at 2550426.
Use the same time-zone export as [the point example](../examples/pip/export.sh).
The generator checks the SHA-256 of the complete input. Copy the same file
to the second machine. No test needs network access to load map records.

```sh
./tests.sh
tests/parity/measure.sh
mkdir -p target/zones
(cd target/zones &&
 python3 ../../../blood-geo/results/zones/sample.py ../../data/pip/zones.csv &&
 python3 ../../tests/parity/zones.py)
../zenc/zc build bench-geom.zc --release -q -o target/geom04 -I. \
  $(geos-config --cflags) $(geos-config --clibs)
target/geom04 target/zones/pairs.bin >target/geom.csv
(cd target/zones && python3 ../../tests/parity/zones.py ../geom.csv)
```

Use the sibling project's results/zones/setup.py for the Blood comparison.
Call its executable with `real zones.bin 15` from the directory holding
the same zones.bin. Neither reference package is a runtime dependency.

## 0.4.2 follow-up

The [0.4.2 Geom results](../results-geom-042.csv) use the same 96 polygons
and commands above. Each time is the median of 15 runs in milliseconds
for the entire batch.

| Machine | Operation | 0.4.0 | 0.4.2 |
|---|---|---:|---:|
| Mac M4 Max | Distance | 4.615000 | 0.243000 |
| Mac M4 Max | Nearest points | 4.525000 | 0.186000 |
| Spark1 GB10 | Distance | 4.352790 | 0.307121 |
| Spark1 GB10 | Nearest points | 4.210645 | 0.242897 |

A vertex scan supplies an upper bound that lets point queries skip distant
segments before exact projection. These queries bypass the packed tree.
Measuring the effect of nearest-first traversal requires a separate workload.

Both machines passed the test suite, eight examples, the three-engine
join comparison and 500 rational checks. The exact reference also confirmed
all 96 areas and centroids on each machine. On the Mac, the CSV join of
27,742 zones and 10,000 points reproduced the previous output byte for byte.

The 4,744-case Mac differential run retained the 0.4.0 GEOS result hash
`9075981ed8c688c6`. There were 744 mismatches across 153 input pairs,
plus 552 separate short-pattern differences. See the
[case analysis and reproduction steps](../tests/parity/known.md#the-042-suite).
