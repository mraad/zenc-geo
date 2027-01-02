# zenc-geo

## A personal note

I started programming in 1982 on a Commodore 64, and my first language was BASIC. An engineering class required me to learn Pascal, and I later took an advanced course in 8086 assembly. That completely changed how I view the inside of a machine.

Although Pascal was my first high-level language, working with assembly gave me a deep understanding of bits and bytes, their shifts, and how they move through registers. That is what hooked me. At the time, I built an accounting system in assembly.

A friend introduced me to C, more low-level than Pascal but higher-level than assembly, and I was hooked.

Around that time Sun Microsystems had just launched, and we needed to interact directly with hardware for digital I/O signal processing. Sun was the best platform for that, so I built an airport noise monitoring system that performed exceptionally well. For my master's thesis, I created a gear flaw detection system for Navy gearboxes in Pensacola, Florida, using the same setup.

I have always loved C and, for many years, skipped C++. When Java arrived, it transformed my world; C and Java were interoperable, and I dove into Java enthusiastically. Yet my love for C never waned. Seeing the Zen C project reminded me of my roots. Though it isn't "modern C", it adds a nice twist, which inspired me to implement this project.

2D geometry in [Zen C](https://github.com/zenc-lang-ce/zenc): area, centroid, convex hull, point in polygon, intersection, buffer, spatial join and the ten OGC predicates. The project compares each operation with [GEOS](https://libgeos.org) and with the Rust crate [`geo`](https://github.com/georust/geo).

> **This is an experiment.** It is not a library for production use. The results apply to five types of machine and to synthetic data.

<p align="center"><img src="docs/images/operations.png" width="640" alt="Dot chart of the native Zen C time and the Rust geo time, divided by the GEOS time, for seven operations"></p>

*Time of the native programs, divided by the GEOS time. A value below 1× is faster than GEOS. Intel Xeon 8559C, 100,000 polygons with 64 vertices, one thread.*

**Contents:** [A personal note](#a-personal-note) · [What it does](#what-it-does) · [Results](#results) · [Start](#start) · [Version](#version) · [Use a module](#use-a-module) · [Accuracy](#accuracy) · [Limits](#limits) · [Documentation](#documentation) · [License](#license)

## What it does

Zen C is a systems programming language. Its compiler, `zc`, writes C code and then calls a C compiler. This project answers two questions:

1. How much time does a Zen C program lose when it calls GEOS? The answer is almost none.
2. How fast is geometry code that is written in Zen C? The answer is in the section [Results](#results).

<p align="center"><img src="docs/images/modules.png" width="640" alt="Diagram: your program imports native.zc, overlay.zc, buffer.zc, relate and geos.zc; only geos.zc uses the GEOS library"></p>

*The modules. Each module works without the others. Only `geos.zc` needs GEOS.*

| To do this | Use | Input |
|---|---|---|
| Find the area, the centroid or the convex hull | `native.zc` | Polygon with one ring |
| Measure area, length, perimeter and centroid | `relate/measure.zc` | Finite 2D geometries |
| Construct a convex hull | `relate/hull.zc` | Finite 2D geometries |
| Find distance, nearest points or test a radius | `relate/proximity.zc` | Two finite 2D geometries |
| Read bounded WKB and write either byte order | `relate/wkb.zc` | 2D WKB without SRID |
| Find if a point is in a polygon | `native.zc`, or `relate/` for points on the boundary | Polygon with one ring, or all 2D types |
| Find the common area of two polygons | `overlay.zc` | Simple polygons without holes |
| Make a buffer, outward or inward | `buffer.zc` | Simple polygon without holes |
| Find how two geometries relate | `relate/` | All 2D types, also empty and invalid geometries |
| Compare many pairs on threads | `relate/batch.zc` | All 2D types |
| Find the pairs of two lists that meet, on threads | `relate/pairs.zc` | All 2D types |
| Check the range of the coordinates, or the OGC rules | `relate/valid.zc` | All 2D types |
| [Apply a geometry ingestion policy](docs/how-it-works.md#geometry-ingestion) | `relate/ingest.zc` | Strict, repair, audit or quarantine |
| Make a valid geometry from an invalid one | `relate/repair.zc` | All 2D types |
| Call all other GEOS functions | `geos.zc` | All GEOS types |

[What made my spatial join faster?](https://thunderheadxpler.blogspot.com/2026/12/is-zen-c-faster-than-geos-geometry-in.html) I measured the cost of calling GEOS separately from the cost of the join.

## Results

All times are from 2026-12-21, with GEOS 3.15.1 and `geo` 0.33. For each operation, the programs give the same checksum. [`docs/benchmarks.md`](docs/benchmarks.md) has the method, all tables and the causes.

| Comparison on five types of machine | Time |
|---|---|
| GEOS from Zen C, against GEOS from Rust: four of the seven operations on all machines | 0.99× to 1.01× |
| Native area, centroid, convex hull and point in polygon, against GEOS | 0.07× to 0.93× |
| Native intersection, against GEOS | 0.06× |
| Native intersection, against Rust `geo` | 0.15× to 0.17× |
| Native buffer, against GEOS | 0.16× to 0.20× |
| Native join on one thread, against a GEOS join on one thread | 28 to 37 times as fast |
| Native predicates, against GEOS | 0.20× to 0.95× |

**The gain comes from the algorithm and the data layout, not from the language.** The same function in Zen C, C++ and Rust takes the same time within 9 %. The native intersection also does less work than GEOS: it has no robust predicates and makes no geometry object.

### Spatial join

The join compares each polygon with each square tile near it, and adds the areas of the intersections. With 48 threads, 1,000,000 polygons and 8,008,000 tiles take 0.65 s.

<p align="center"><img src="docs/images/join.png" width="640" alt="Join time of GEOS and native Zen C on five machines, on a logarithmic scale"></p>

*Join of 100,000 polygons and 800,800 tiles on one thread. The value on each line is the GEOS time divided by the native time. The scale is logarithmic.*

### Threads

`relate/batch.zc` divides the pairs between threads. The results are the same for each number of threads.

<p align="center"><img src="docs/images/threads.png" width="640" alt="Two line charts of time against number of threads for GEOS, Rust geo and Zen C"></p>

*Time of 100,000 pairs of polygons with 100 vertices, on a machine with 192 vCPUs. The two scales are logarithmic.*

## Start

You need `git`, `make` and a C compiler (gcc or clang), on macOS or Linux. The first examples do not need GEOS.

1. Clone the compiler and this project into one directory:

   ```sh
   git clone https://github.com/zenc-lang-ce/zenc.git
   git clone https://github.com/mraad/zenc-geo.git
   ```

2. Select the compiler version of the measurements:

   ```sh
   git -C zenc checkout 071746b2
   ```

3. Build the compiler:

   ```sh
   make -C zenc
   ```

4. Go to the project directory:

   ```sh
   cd zenc-geo
   ```

5. Make a directory for the output:

   ```sh
   mkdir -p target
   ```

6. Run an example:

   ```sh
   ../zenc/zc run examples/predicates.zc -q -o target/predicates
   ```

   The output is:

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

To run the tests and the benchmarks, install GEOS or use the Docker image. [`docs/setup.md`](docs/setup.md) has the procedures.

## Version

Version **0.4.2** indexes multipart comparisons by height and visits only rings hit by the ray.
Version **0.4.1** speeds up distance and nearest points for single points.
Version **0.4.0** added general measurements, proximity, convex hulls, bounded WKB,
serialization and validation diagnostics. The [park example](examples/park.zc)
builds a polygon with a hole and checks its big-endian round trip.

```sh
../zenc/zc run examples/park.zc --release -q -o target/park
# land 96, fence 48, center (5,5), shore 1
```

Read the [API and rounding rules](docs/how-it-works.md#bounded-input-and-joins)
and [measurements on two ARM64 CPUs](docs/geom-04.md).
A malformed relation pattern now gives REL_ERROR even on disjoint inputs.
Existing native polygon benchmarks keep their original algorithms.

See the [geometry backlog](tasks/features.md) for proposed additions.

## Use a module

For WKB from a file or network, use the [ingestion policy checker](docs/how-it-works.md#geometry-ingestion)
before a join. Strict mode rejects invalid records. Audit reports problems
without returning geometry. Quarantine lets you set bad rows aside, and
repair can return a different geometry type. See the
[worked example and expected statuses](docs/how-it-works.md#read-the-policy-report).

1. Put the import at the top of your file. Use the path from your file:

   ```zc
   import "../zenc-geo/relate/relate.zc"
   ```

2. Make a geometry:

   ```zc
   let g = geom_new();
   geom_begin(g, G_POINT);
   geom_ring(g);
   geom_xy(g, 1.0, 2.0);
   geom_end(g);
   if (!geom_done(g)) { /* g.err has the cause */ }
   ```

3. Make one scratch memory for each thread:

   ```zc
   let s = rel_scratch();
   ```

4. Call a predicate. `other` is a second geometry:

   ```zc
   let r = rel_intersects(g, other, s); // 1 true, 0 false, 2 error
   ```

[`examples/README.md`](examples/README.md) explains seven full programs and their output. One of them finds the polygon of each point in your own data.

## Accuracy

| Module | Test (against GEOS 3.15.1 if not stated) | Result |
|---|---|---|
| `relate/` | GEOS and JTS test files, and random pairs, against exact arithmetic | 0 wrong answers ([`known.md`](tests/parity/known.md)) |
| `overlay.zc` | 3,000 random pairs | All relations are the same. The largest relative area error is 3.2e-14 |
| `overlay.zc` | 6,000 pairs of shapes on a grid | No wrong result. 2,428 pairs give an error |
| `buffer.zc` | 35,643 buffers, outward and inward | The same number of rings and vertices. The largest relative area error is 3.5e-15 |

<p align="center"><img src="docs/images/parity.png" width="640" alt="Diagram: a pair of shapes goes to relate and to GEOS, and the results of each call are compared"></p>

*The test of the predicates. It compares each call in the two argument orders.*

`relate/` gives the exact answer for valid shapes with finite coordinates. GEOS 3.15.1 does not always do this: it is wrong for some collections and lines, for edges that almost touch, and for very large or very small coordinates. For these inputs the results are different on purpose.

## Limits

- `overlay.zc` and `buffer.zc` accept only simple polygons without holes.
- `overlay.zc` and `buffer.zc` can return an error if boundaries meet at a vertex or along an edge. Shapes on a grid, such as parcels, give many errors. For this input, call GEOS.
- Zen C does not check array indexes automatically. Set WKB budgets before reading external input.
- Coordinates are on a plane. Longitude and latitude are not on a sphere: an edge is a straight line in degrees.
- `relate/` does not read WKT, and does not support Z, M or SRID.
- Zen C is before version 1.0. A later compiler can need changes in this project.

[`docs/benchmarks.md`](docs/benchmarks.md#6-limits) has the full list.

## Documentation

| Document | Contents |
|---|---|
| [`docs/setup.md`](docs/setup.md) | Installation, tests, benchmarks, Docker, settings, troubleshooting, [compiler updates](docs/setup.md#12-stay-in-sync-with-the-compiler) |
| [`docs/how-it-works.md`](docs/how-it-works.md) | Architecture, files, algorithms with figures |
| [`docs/benchmarks.md`](docs/benchmarks.md) | Method, machines, all times, findings, limits, terms |
| [`docs/relate-design.md`](docs/relate-design.md) | Design of the predicates, sources, test method |
| [`docs/zenc-notes.md`](docs/zenc-notes.md) | The compiler repositories, and the compiler problems that this project found |
| [`examples/README.md`](examples/README.md) | Seven programs, explained line by line of output |
| [`tests/parity/known.md`](tests/parity/known.md) | Known GEOS problems, and the decision for each |

The data generator and the Rust programs come from [hare-geo](https://github.com/mraad/hare-geo), which compares Rust, Hare, Mojo and Inko on the same operations.

## License

This project uses the MIT License. See [`LICENSE`](LICENSE).

The method of `relate/` comes from RelateNG in the JTS Topology Suite, by Martin Davis. [`relate/LICENSE-JTS.txt`](relate/LICENSE-JTS.txt) has its license. GEOS has the LGPL 2.1 license, and is not part of this repository.
