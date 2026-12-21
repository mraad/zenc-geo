# zenc-geo

> **This is an experiment.** It is not a library for production use. It adds the Zen C language to the [hare-geo](https://github.com/mraad/hare-geo) experiment: how fast is 2D geometry code in Zen C, compared with Rust and with GEOS? The results apply to five machine types and synthetic data: one data set for the main operations (section 6), and one for the spatial predicates (section 8.12).

To use the code in a program, start with the [examples](#127-run-the-examples).

## 1. Summary

This project compares four implementations of the same geometry operations:

| Implementation | Language | Geometry engine |
|---|---|---|
| `rust-geo` | Rust | `geo` 0.33 crate. Pure Rust. hare-geo's program, unchanged. |
| `rust-geos` | Rust | `geos` 11.3 crate → GEOS C library 3.15.1. hare-geo's program, unchanged. |
| `zenc-geos` | Zen C | `geos.zc` → GEOS C library 3.15.1. |
| `zenc-native` | Zen C | Small native port in `native.zc`, `overlay.zc` and `buffer.zc`. Pure Zen C. |

The main results:

1. **The binding adds almost no cost.** For five of the seven operations on Linux, `zenc-geos` takes 0.97× to 1.01× the `rust-geos` time. The exceptions are area (0.86× to 1.11×), and load at N = 10,000 (1.2× to 1.5×, see 4). On the Mac, the range is 1.00× to 1.04×, except centroid (0.79×).
2. **Native Zen C is near Rust `geo`, and faster for simple loops on Linux.** For area, centroid and point in polygon, `zenc-native` takes 0.43× to 1.17× the Rust time. As in hare-geo, the cause is less work for each vertex, not faster code (section 8.2).
3. **Convex hull is near Rust.** `zenc-native` takes 0.80× to 1.25× the Rust time. The comparison is inlined, as in Rust and Mojo. Hare needed 6.7× because its sort calls a function pointer.
4. **On Linux, load measures the glibc allocator.** At N = 10,000, `zenc-native` load takes 2.6× to 3.8× the Rust time on Linux. The cause is page faults: glibc gives the freed memory back to the operating system after each pass. In a test with a higher glibc trim threshold, the Zen C time decreased from 3.54 ms to 0.95 ms. On the Mac, load takes 1.19× to 1.31× the Rust time.
5. **Native Zen C is faster than GEOS** for all seven native operations on all machines: 0.06× to 0.93× the GEOS time.
6. **Native intersection is 6× to 7× faster than Rust `geo`** (0.15× to 0.17× the time) and 16× to 18× faster than GEOS, with the same checksum. It does less work: no robust predicates, no snapping and no output geometry (section 8.7).
7. **An indexed native join is 28× to 37× faster than a GEOS join, and threads scale it.** One thread joins 100,000 polygons with 800,800 tiles in 0.86 s to 2.4 s. On 48 vCPUs (xeon48), 1,000,000 polygons and 8,008,000 tiles take 0.65 s, 23× faster than one thread. A raster filter (APRIL) makes the one-thread join 16 % to 24 % slower on this data (section 8.8).
8. **Native buffer is 5× to 6× faster than GEOS, with the same result.** It takes 0.16× to 0.20× the GEOS time and 0.15× to 0.18× the Rust `geo` time. These times are for distance 0.1. In 35,643 test cases, with positive and negative distances, the area, the number of rings and the number of vertices agree with GEOS (section 8.10).
9. **Zen C needs no binding layer.** One line, `include <geos_c.h>`, makes the full GEOS C API available. Hare needs one declaration for each function.
10. **The ten OGC predicates and the DE-9IM matrix are native too, with the GEOS results.** 98,000,000 random pairs and the GEOS and JTS test files give 0 mismatches (section 10.3). The calls usually take 0.4× to 0.6× the GEOS time (section 8.12), and they scale over threads (section 8.13).
11. **Zen C is not faster than C++ or Rust by itself.** The same function in the three languages takes the same time within 9 %. The gains come from the algorithm and the data layout (section 8.12).
12. **The compiler has one open problem for this project.** The port found five `zc` bugs and one documentation error. The active compiler repository, [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc), has corrected all but one of them (section 11). They change no result in this report.

## 2. Terms

| Term | Meaning |
|---|---|
| Zen C | A systems programming language that compiles to C. Its compiler, `zc`, writes C code and then calls a C compiler (here clang or gcc). The tables of sections 6, 7, 8.8, 8.9, 8.12 and 8.13 used [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc) at commit `071746b2`, plus a local correction (section 5). |
| GEOS | A C++ library for 2D geometry. It supplies a C API, `libgeos_c`. PostGIS, QGIS and Shapely use it. |
| `geo` | The main pure-Rust geometry crate from the georust project. |
| hare-geo | The parent experiment. It compares Rust, Hare, Mojo and Inko on the same operations. |
| WKB | Well-Known Binary. A standard binary format for geometry. |
| Pass | One run of one operation over all polygons in the data set. |
| Checksum | One number from each pass, for example the sum of all areas. It shows that two implementations calculate the same result. |
| Join | Here: each polygon against each square tile whose envelope meets it. For each pair, the join finds the relation and adds the area of the intersection. |
| Relation | disjoint (no common point), touches (only boundary points in common), within (one inside the other), or overlaps (the interiors cross). |
| Shard | A range of polygons that one process joins. `dist.sh` gives one shard to each machine. |

## 3. Scope

zenc-geo uses the method, the data and the operations of hare-geo without changes. Read hare-geo sections 3 to 6 for the details. In short:

- **Binding.** Zen C calls the GEOS C API for every operation. This part measures the cost of the binding.
- **Native port.** Five simple algorithms are written in Zen C. This part measures the speed of the language. GEOS and Rust `geo` are the references.

| Operation | Checksum | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---|:-:|:-:|:-:|:-:|
| load: read all polygons from WKB | polygon count | ✔ | ✔ | ✔ | ✔ |
| area (shoelace formula) | sum of areas | ✔ | ✔ | ✔ | ✔ |
| centroid (area-weighted) | sum of x + y | ✔ | ✔ | ✔ | ✔ |
| convex hull (monotone chain) | sum of hull areas | ✔ | ✔ | ✔ | ✔ |
| point in polygon (crossing number) | count of points inside | ✔ | ✔ | ✔ | ✔ |
| intersection of polygon *i* and *i*+1 | sum of areas | ✔ | ✔ | ✔ | ✔ |
| buffer 0.1 | sum of areas | ✔ | ✔ | ✔ | ✔ |

The native intersection (`overlay.zc`, section 10.1) and the native buffer (`buffer.zc`, section 10.2) work for simple polygons without holes. They return an error for input where they cannot decide. The native buffer accepts positive and negative distances, with round joins. The polygon and tile join (`join.zc`, section 8.8) is new in zenc-geo: hare-geo does not have it.

## 4. Method

The method is the same as in hare-geo:

1. The data generator (`gen.zc`) makes the data with a fixed seed. It is a port of the generator of hare-geo, and writes the same bytes on the same machine. Each polygon is star-shaped and has 64 vertices. There are 1,000,000 points in total.
2. Each program loads the data files into memory.
3. Each program does 2 warm-up passes, then 10 timed passes of each operation. It records the median time and the minimum time.
4. `run.sh` repeats this three times (three rounds). The result tables show the median of the three round medians.
5. `run.sh` compares each checksum with the `rust-geos` checksum. The tolerance is 1e-9 (relative). For intersection, it is 1e-6. For `geo` buffer, it is 1e-3. If one checksum is different, `run.sh` stops with a non-zero exit code. Without the Rust programs, the reference is `zenc-geos`.

Conditions:

- All programs use one thread.
- The Rust programs are hare-geo's programs. `run.sh` builds them from hare-geo with `--release`, fat LTO and one codegen unit. The build output goes into `zenc-geo/target`. hare-geo is not changed.
- The Zen C program is built with `zc build --release`. This gives `-O3` to the C compiler. There is no LTO and no `-march=native`.

## 5. Machines

| Name | CPU | System | C compiler for the Zen C output |
|---|---|---|---|
| m4pro | Apple M4 Pro (arm64), 14 cores | macOS 27.3, bare metal | Apple clang 21 |
| xeon96 | Intel Xeon Platinum 8559C (x86_64), 96 vCPUs | Ubuntu 24.04, KVM virtual machine (cloud) | gcc 16.2 |
| xeon48 | Intel Xeon Platinum 8559C (x86_64), 48 vCPUs | Ubuntu 24.04, KVM virtual machine (cloud) | gcc 16.2 |
| xeon192 | Intel Xeon Platinum 8559C (x86_64), 192 vCPUs | Ubuntu 24.04, KVM virtual machine (cloud) | gcc 16.2 |
| e5 | Intel Xeon E5-1620 v3, 3.5 GHz (x86_64, 2014), 8 threads | Ubuntu 22.04, bare metal | gcc 16.2 |
| orin | NVIDIA Jetson AGX Orin (arm64), 12 Cortex-A78AE cores | Ubuntu 24.04, bare metal | gcc 16.2 |
| spark | NVIDIA DGX Spark (arm64), 10 Cortex-X925 and 10 Cortex-A725 cores | Ubuntu 24.04, bare metal | gcc 16.2 |
| Mac | Apple M4 Max (arm64) | macOS, bare metal | Apple clang |

- **Linux:** the runs of sections 6, 7, 8.8, 8.9, 8.12 and 8.13 used the Docker image of section 12.8. Thus, for these runs, the Linux machines have the same gcc 16.2, GEOS 3.15.1 (built with that gcc), Rust 1.100.1 and glibc 2.41. The container does not change the times (section 12.8).
- **m4pro:** the programs ran directly on macOS, with GEOS 3.15.1 built from source with Apple clang, and Rust 1.100.1.
- xeon96, xeon48 and xeon192 have the same CPU type. The report treats them as one machine type, "Xeon 8559C". Each row of a table ran on one of them.
- On spark, the container could use only the ten fast cores (Cortex-X925). The join with 20 threads and the distributed join (section 8.8) ran outside the container, on all 20 cores.
- `zc`: [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc) `main` at `071746b2`, plus a local correction for [#685](https://github.com/zenc-lang-ce/zenc/issues/685) and [#686](https://github.com/zenc-lang-ce/zenc/issues/686). zenc-geo does not need it: it avoids both problems. m4pro used a later version of the correction. The C code for the benchmark programs is the same with both.
- **Mac:** it was in use for other work, so no table of times uses it, except the older comparison in section 8.11. It ran tests (sections 8.7 and 11).
- The data files of `run.sh` are the same on all Linux machines. On macOS the last bits are different (section 12.6). The generator uses a fixed seed.
- All checksums agree on all machines (`run.sh` prints `all checksums agree`).

The results are not comparable with the tables in hare-geo. hare-geo used a different machine (an Arch Linux virtual machine on Apple silicon).

## 6. Results

Time in ms for one pass. Lower is better. Each value is the median of three round medians. The raw data is in `results-<machine>.csv`.

All rows were measured on 2026-12-21, with the current code. Each row ran on one machine, with all four programs in turn. On xeon96, xeon48, orin and spark, the load average was 1.0 to 1.1 at the end of each run, from the benchmark itself. On m4pro and e5, a script examined the processor during the run. If other work used it, the script stopped the run and started it again.

### 6.1 m4pro

**N = 10,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 0.389 | 4.63 | 4.83 | 0.509 |
| area | 0.263 | 0.329 | 0.341 | 0.307 |
| centroid | 0.717 | 5.29 | 4.16 | 0.496 |
| convex hull | 13.7 | 32.5 | 32.7 | 16.5 |
| point in polygon | 66.7 | 103 | 104 | 61.9 |
| intersection | 229 | 573 | 575 | 34.8 |
| buffer 0.1 | 1073 | 816 | 823 | 165 |

**N = 100,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 5.8 | 56.3 | 56.4 | 6.88 |
| area | 4.43 | 6.21 | 6.32 | 5.09 |
| centroid | 7.13 | 54 | 42.6 | 5.81 |
| convex hull | 134 | 325 | 325 | 167 |
| point in polygon | 66.5 | 236 | 235 | 65.7 |
| intersection | 2259 | 5789 | 5817 | 350 |
| buffer 0.1 | 10789 | 8256 | 8284 | 1668 |

### 6.2 Xeon 8559C (xeon96 and xeon48)

**N = 10,000 (xeon48): time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 0.907 | 10.3 | 14.7 | 3.34 |
| area | 0.63 | 0.77 | 0.852 | 0.558 |
| centroid | 1.6 | 8.29 | 8.37 | 0.832 |
| convex hull | 23 | 64.3 | 64.2 | 22.1 |
| point in polygon | 106 | 152 | 153 | 115 |
| intersection | 380 | 962 | 960 | 55.9 |
| buffer 0.1 | 1749 | 1676 | 1681 | 275 |

**N = 100,000 (xeon96): time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 36.3 | 180 | 183 | 43 |
| area | 6.95 | 8.63 | 9.44 | 6.57 |
| centroid | 19 | 102 | 102 | 10.2 |
| convex hull | 283 | 792 | 789 | 272 |
| point in polygon | 136 | 418 | 418 | 151 |
| intersection | 4668 | 11881 | 11853 | 689 |
| buffer 0.1 | 21627 | 20713 | 20714 | 3374 |

The two sizes come from two machines of the same type. In the earlier runs, xeon48 took 0.80× to 0.91× the xeon96 time for the same row (section 8.6). Thus compare the programs in one table, not the two sizes.

### 6.3 e5

**N = 10,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 2.25 | 17.6 | 26 | 7.45 |
| area | 1.41 | 2.83 | 2.45 | 0.939 |
| centroid | 2.67 | 14.3 | 14.4 | 1.22 |
| convex hull | 32.4 | 83.5 | 83.6 | 26.5 |
| point in polygon | 116 | 199 | 200 | 124 |
| intersection | 476 | 1277 | 1276 | 71.9 |
| buffer 0.1 | 2240 | 2351 | 2360 | 381 |

**N = 100,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 60.4 | 270 | 275 | 72.7 |
| area | 16.8 | 28.9 | 25 | 11 |
| centroid | 29.4 | 144 | 143 | 12.5 |
| convex hull | 325 | 837 | 835 | 259 |
| point in polygon | 120 | 457 | 458 | 130 |
| intersection | 4732 | 12807 | 12797 | 720 |
| buffer 0.1 | 22421 | 23622 | 23665 | 3811 |

### 6.4 orin

**N = 10,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 2.51 | 22.8 | 27 | 6.55 |
| area | 1.02 | 1.6 | 1.64 | 0.962 |
| centroid | 3.35 | 15.5 | 15.7 | 1.93 |
| convex hull | 36.5 | 105 | 105 | 30.4 |
| point in polygon | 140 | 249 | 250 | 126 |
| intersection | 523 | 1474 | 1474 | 85.3 |
| buffer 0.1 | 2384 | 2755 | 2756 | 436 |

**N = 100,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 52.8 | 291 | 292 | 68.4 |
| area | 10.3 | 16.6 | 17.3 | 9.7 |
| centroid | 34 | 157 | 157 | 19.3 |
| convex hull | 364 | 1048 | 1037 | 304 |
| point in polygon | 145 | 584 | 584 | 131 |
| intersection | 5255 | 14769 | 14800 | 851 |
| buffer 0.1 | 23957 | 27720 | 27603 | 4372 |

### 6.5 spark

**N = 10,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 0.639 | 7.21 | 10.9 | 2.45 |
| area | 0.296 | 0.6 | 0.579 | 0.305 |
| centroid | 0.735 | 6.51 | 6.34 | 0.471 |
| convex hull | 14 | 41.9 | 42.1 | 15.5 |
| point in polygon | 62.6 | 106 | 105 | 56.4 |
| intersection | 224 | 586 | 586 | 37.4 |
| buffer 0.1 | 1054 | 1020 | 1029 | 186 |

**N = 100,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 28.3 | 115 | 119 | 30.9 |
| area | 3.52 | 7.01 | 7.03 | 3.15 |
| centroid | 7.56 | 64 | 64.6 | 4.67 |
| convex hull | 140 | 420 | 422 | 156 |
| point in polygon | 64.4 | 249 | 249 | 58.4 |
| intersection | 2253 | 5860 | 5873 | 376 |
| buffer 0.1 | 10577 | 10233 | 10300 | 1870 |

## 7. Ratios

A value of 1× means the same speed. A value below 1× means that Zen C is faster. Each cell shows m4pro / Xeon 8559C / e5 / orin / spark.

### 7.1 Binding: zenc-geos ÷ rust-geos

| Operation | N = 10,000 | N = 100,000 |
|---|---|---|
| load (WKB) | 1.04 / 1.43 / 1.48 / 1.18 / 1.51 | 1.00 / 1.01 / 1.02 / 1.01 / 1.04 |
| area | 1.04 / 1.11 / 0.86 / 1.02 / 0.96 | 1.02 / 1.09 / 0.86 / 1.04 / 1.00 |
| centroid | 0.79 / 1.01 / 1.00 / 1.01 / 0.97 | 0.79 / 1.00 / 1.00 / 1.00 / 1.01 |
| convex hull | 1.01 / 1.00 / 1.00 / 1.00 / 1.00 | 1.00 / 1.00 / 1.00 / 0.99 / 1.00 |
| point in polygon | 1.00 / 1.00 / 1.01 / 1.00 / 0.99 | 1.00 / 1.00 / 1.00 / 1.00 / 1.00 |
| intersection | 1.00 / 1.00 / 1.00 / 1.00 / 1.00 | 1.00 / 1.00 / 1.00 / 1.00 / 1.00 |
| buffer 0.1 | 1.01 / 1.00 / 1.00 / 1.00 / 1.01 | 1.00 / 1.00 / 1.00 / 1.00 / 1.01 |

### 7.2 Native: zenc-native ÷ rust-geo

| Operation | N = 10,000 | N = 100,000 |
|---|---|---|
| load (WKB) | 1.31 / 3.69 / 3.31 / 2.61 / 3.83 | 1.19 / 1.18 / 1.20 / 1.29 / 1.09 |
| area | 1.17 / 0.89 / 0.66 / 0.94 / 1.03 | 1.15 / 0.95 / 0.65 / 0.95 / 0.90 |
| centroid | 0.69 / 0.52 / 0.46 / 0.58 / 0.64 | 0.81 / 0.53 / 0.43 / 0.57 / 0.62 |
| convex hull | 1.20 / 0.96 / 0.82 / 0.83 / 1.11 | 1.25 / 0.96 / 0.80 / 0.83 / 1.11 |
| point in polygon | 0.93 / 1.08 / 1.06 / 0.90 / 0.90 | 0.99 / 1.11 / 1.09 / 0.90 / 0.91 |
| intersection | 0.15 / 0.15 / 0.15 / 0.16 / 0.17 | 0.15 / 0.15 / 0.15 / 0.16 / 0.17 |
| buffer 0.1 | 0.15 / 0.16 / 0.17 / 0.18 / 0.18 | 0.15 / 0.16 / 0.17 / 0.18 / 0.18 |

### 7.3 Native: zenc-native ÷ rust-geos (GEOS)

| Operation | N = 10,000 | N = 100,000 |
|---|---|---|
| load (WKB) | 0.11 / 0.32 / 0.42 / 0.29 / 0.34 | 0.12 / 0.24 / 0.27 / 0.24 / 0.27 |
| area | 0.93 / 0.72 / 0.33 / 0.60 / 0.51 | 0.82 / 0.76 / 0.38 / 0.58 / 0.45 |
| centroid | 0.09 / 0.10 / 0.09 / 0.12 / 0.07 | 0.11 / 0.10 / 0.09 / 0.12 / 0.07 |
| convex hull | 0.51 / 0.34 / 0.32 / 0.29 / 0.37 | 0.51 / 0.34 / 0.31 / 0.29 / 0.37 |
| point in polygon | 0.60 / 0.76 / 0.62 / 0.51 / 0.53 | 0.28 / 0.36 / 0.28 / 0.22 / 0.23 |
| intersection | 0.06 / 0.06 / 0.06 / 0.06 / 0.06 | 0.06 / 0.06 / 0.06 / 0.06 / 0.06 |
| buffer 0.1 | 0.20 / 0.16 / 0.16 / 0.16 / 0.18 | 0.20 / 0.16 / 0.16 / 0.16 / 0.18 |

## 8. Findings

### 8.1 The Zen C binding adds almost no cost

- For centroid, convex hull, point in polygon, intersection and buffer, `zenc-geos` takes 0.97× to 1.01× the `rust-geos` time on Linux. Most values are 1.00×.
- Area is a short call, so its ratio changes more: 0.86× on e5, 1.09× to 1.11× on the Xeon, and 0.96× to 1.04× on orin and spark. In the runs with older gcc versions, e5 had 0.99× to 1.11×.
- On m4pro, the range is 1.00× to 1.04×, except centroid: 0.79× at both sizes. The experiment did not examine the cause.
- Load at N = 10,000 on Linux is also an exception (1.18× to 1.51×). See section 8.4.
- For heavy operations, the time is in GEOS. The calling language has no measurable effect.

### 8.2 Native Zen C is near Rust, and does less work for each vertex

- Area, centroid and point in polygon take 0.43× to 1.17× the Rust `geo` time.
- These are the same loops as in hare-geo. The `geo` functions do more work: the `geo` area shifts each coordinate by the first coordinate, and the `geo` centroid and point-in-polygon functions accept all geometry types and test boundary cases (hare-geo section 8.6). Thus a value below 1× does not show that Zen C makes faster code than Rust. The `zenc-native` area now also shifts x by the first x (section 8.11).
- Zen C compiles to C. The loops index a raw pointer, and there are no bounds checks. The result is the same code that a C programmer writes.
- For each area and centroid row, the ratio on each Linux machine (0.43× to 1.03×) is lower than on m4pro (0.69× to 1.17×). On Linux, gcc compiles the Zen C output; on the Mac, clang does. The experiment did not test whether the compiler is the cause.

### 8.3 Convex hull is near Rust

- `zenc-native` convex hull takes 0.80× to 1.25× the Rust time.
- The sort compares points with a small function. The C compiler inlines it into the sort (examined in the Mac binary: `sort_points` has no call to `point_lt`).
- Compare hare-geo: Hare takes 6.7× the Rust time, because its sort calls the compare function through a pointer.
- Zen C's own generic sort (`std/sort.zc`) cannot sort a struct (section 11.2). The port uses a copy of the same quicksort for points.

### 8.4 On Linux, load measures the allocator

Load parses all polygons and then frees them. Each pass allocates 10,000 or 100,000 blocks of approximately 1 KB.

- On Linux at N = 10,000, `zenc-native` load takes 2.6× to 3.8× the Rust time. `zenc-geos` load takes 1.2× to 1.5× the `rust-geos` time.
- The cause is the glibc allocator. When the freed memory is at the top of the heap, glibc gives it back to the operating system. The next pass then gets page faults when it uses the memory again.
- A test on xeon96 at N = 10,000 confirms this. With the glibc tunable `glibc.malloc.trim_threshold=268435456`:

  | Implementation | Load, default (ms) | Load, higher trim threshold (ms) |
  |---|---:|---:|
  | zenc-native | 3.54 | 0.95 |
  | zenc-geos | 17.7 | 12.6 |
  | rust-geo | 1.03 | 1.04 |
  | rust-geos | 12.5 | 12.7 |

- At N = 100,000, Rust load is also slow on xeon96: 36 ms, 36× its N = 10,000 time. In the same test, without the NaN check, `zenc-native` load was also 36 ms, and 10.0 ms with the higher trim threshold. This fits page faults in both languages at N = 100,000, and the ratio was 1×. With the NaN check, it is 1.18× (section 7.2). The Rust page faults at N = 100,000 were not measured: xeon96 went offline during that test.
- Why Rust avoids the page faults at N = 10,000 is not known. In a small C test, to free a large block first (this raises glibc's dynamic trim threshold) did not remove the page faults.
- The tests above used the version without the test for NaN and infinity. In the first run with that test, `zenc-native` load was 4 % to 12 % slower, except on e5 at N = 10,000 (5 % faster).
- macOS has a different allocator. On the Mac, load took the same time as Rust without the NaN test. With it, load takes 1.19× to 1.31× the Rust time on m4pro.
- The benchmark keeps the default allocator settings, because real programs use them.

### 8.5 A prepared geometry has a fixed cost

The result from hare-geo section 8.5 is also true here. At N = 100,000, each polygon has only 10 test points, and GEOS spends most of the point-in-polygon time to prepare each polygon. `zenc-native` takes 0.51× to 0.76× the GEOS time at N = 10,000, and 0.22× to 0.36× at N = 100,000.

### 8.6 The machines

- m4pro and spark are the fastest. m4pro has the lowest time in 41 of 56 cells, and spark in 15, most of them for `zenc-native` and `rust-geo`. One thread is in use, and both have very fast single cores.
- Without load, spark takes 0.62× to 1.82× the m4pro time, the Xeon 8559C 1.3× to 2.7×, orin 1.8× to 4.9×, and e5 1.6× to 8.6×. xeon96 and xeon48 are virtual machines. Their CPU is a server CPU, made for many threads, not for one fast thread.
- For load, the Linux machines take 1.6× to 15× the m4pro time (section 8.4).
- e5, a 2014 desktop CPU without a virtual machine, is near xeon96: for hull, point in polygon, intersection and buffer, its GEOS times are 1.06× to 1.14× the xeon96 times at N = 100,000.
- xeon48 has the same CPU type as xeon96, but in the earlier runs it took 0.80× to 0.91× the xeon96 time for each operation. Both are cloud virtual machines. The experiment did not examine the cause, for example the host load.

### 8.7 Native intersection is faster, and does less work

- `zenc-native` intersection takes 0.15× to 0.17× the Rust `geo` time and 0.06× the GEOS time, on all machines, at both sizes. With gcc 13.3, the Xeon needed 0.21× the Rust time: a newer gcc makes this code faster (section 8.9).
- The checksum (the sum of the intersection areas) is the same as the GEOS checksum to 12 digits: `3.759047973887e+04` at N = 100,000.
- A test compares the native result with GEOS for 3,000 pairs (`tests/test_geos.zc`): the relation agrees for each pair, and the largest relative area error is 1.4e-14 (Mac) and 3.2e-14 (x86_64 Linux).
- The native code does less work than GEOS and `geo`: it has no robust predicates, no snapping, and no output geometry object. It keeps the result rings in a buffer. Thus a part of the difference comes from less work, not from Zen C.
- If a vertex is on the boundary of the other polygon and other edges cross, the native code returns an error, not a result. This did not occur in the data, but it is frequent for shapes on a grid (section 14). GEOS and `geo` give a result for such input.

### 8.8 The join: an index and threads help, a raster filter does not

The join tests each polygon against a lattice of 0.5 × 0.5 tiles that covers each row of polygons ("zonal overlay"). For each polygon and each tile whose envelope meets it, the join finds the relation and adds the intersection area. The tiles partition the plane, so the total area equals the sum of the polygon areas: this is the checksum. The time includes the index build. The WKB parse and the tile generation are not timed. Each value is the median of 3 repetitions. The raw data is in `results-join.csv`. All machines used the same data file.

| Method | m4pro (ms) | xeon48 (ms) | e5 (ms) | orin (ms) | spark (ms) |
|---|---:|---:|---:|---:|---:|
| `geos`: GEOS STRtree, prepared polygon, `GEOSIntersection` | 24,550 | 47,397 | 75,510 | 87,500 | 27,759 |
| `native`: uniform grid index, `overlay.zc` intersection | 864 | 1,504 | 2,219 | 2,385 | 927 |
| `raster`: as `native`, plus the raster filter | 1,037 | 1,871 | 2,631 | 2,759 | 1,099 |
| `geos` ÷ `native` | 28× | 32× | 34× | 37× | 30× |

N = 100,000 polygons, 800,800 tiles, 1,600,000 candidate pairs, one thread.

- All methods give the same counts and the same area on all machines. At N = 1,000,000: disjoint 535,695, within 498,184, overlaps 14,966,121 and touches 0. Random coordinates did not make touches. `tests/test_overlay.zc` tests touches.
- **Threads.** Each thread takes blocks of 64 polygons in turn.

  | Machine | Threads | N = 100,000 (ms) | N = 1,000,000 (ms) | Speedup at N = 1,000,000 |
  |---|---:|---:|---:|---:|
  | m4pro | 1 / 14 | 864 / 91 | 8,745 / 887 | 9.9× |
  | xeon48 | 1 / 48 | 1,504 / 63 | 15,096 / 651 | 23× |
  | e5 | 1 / 8 | 2,219 / 477 | 22,104 / 4,666 | 4.7× |
  | orin | 1 / 12 | 2,385 / 222 | 23,817 / 2,192 | 11× |
  | spark, fast cores | 1 / 10 | 927 / 109 | 9,279 / 1,085 | 8.6× |
  | spark, all cores | 20 | not measured | 763 | 12× |

  xeon48 has two vCPUs for each core, and e5 has 4 cores with 2 threads each. m4pro has 10 fast and 4 slow cores, and two system services used approximately one core. The spark value for 20 threads is the median of 3 separate runs. Thread scaling on m4pro comes from other runs than the table (`m4pro-scale` in `results-join.csv`). Each value is the median of 3 rounds, in ms: 1 thread 9,124, 2 threads 4,640, 4 threads 2,395, 8 threads 1,280, 10 threads 1,077, 12 threads 958, 14 threads 874.
- **The raster filter is slower:** 1.16× to 1.24× the `native` time on one thread, and 1.13× to 1.19× with all threads. It is a two-class raster approximation (APRIL, Georgiadis and Mamoulis 2023). It decides "disjoint" and "tile inside polygon" without geometry. Here 94 % of the candidates cross a polygon boundary, so the filter cannot decide them, and one exact test of a tile and a 64-vertex polygon takes approximately 0.6 µs. The filter is for polygons with thousands of vertices, where the exact test is expensive. Finer raster cells were slower (`docs/index.html`, section 7.3).
- **Distributed.** `dist.sh` gives one shard of the polygons to each machine, in proportion to a calibration run. The table gives the wall time for N = 1,000,000: the median of 3 runs. The raw data is in `results-dist.csv`. Each run gives the same counts, and the same area to 12 digits.

  | Machines | Wall time (ms) | Slowest shard (ms) |
  |---|---:|---:|
  | m4pro | 1,254 | 894 |
  | xeon48 | 1,788 | 658 |
  | m4pro, xeon48, e5 | 1,163 | 354 |
  | m4pro, xeon48, e5, orin, spark | 900 | 227 |

  The join time decreases as expected, but the wall time decreases less: five machines are only 28 % faster than m4pro alone. Each machine opens the 1 GB file and builds its tiles, and xeon48 and e5 are behind a network with a round trip of approximately 100 ms.
- **x86 minimum and maximum.** On x86, gcc compiles `fmin` and `fmax` to library calls, because of their NaN rules. `minmax.h` uses a comparison on x86, and `fmin` on arm64. With gcc 16.2 and N = 1,000,000, the comparison decreases the time of the one-thread join by 49 % on xeon48 (29,783 ms to 15,094 ms) and by 37 % on e5 (35,519 ms to 22,208 ms). On the arm64 machines, the join with a comparison takes 3 % to 10 % more time than with `fmin`. The inputs never contain NaN: `parse_polygon` rejects it.
- **Compilers.** See section 8.9. In an older test with gcc 11.4 on e5, `-march=native` made the join 3 % to 4 % faster at N = 100,000.

### 8.9 A newer C compiler helps on x86

`zc` writes C. The C compiler that `zc` calls (`--cc`) sets the speed of the native code. This test built `bench.zc` and `join.zc` with five compilers in the image of section 12.8, so GEOS and glibc are the same for all of them. gcc 13.3, gcc 14.2 and clang 18.1 are the Debian packages, and clang 23.1 is from `apt.llvm.org`. The programs ran in 3 rounds, one compiler after the other. Each value is the median of the 3 rounds, in ms, at N = 100,000. The value in brackets is the ratio to gcc 16.2, the compiler of the other tables. The raw data is in `results-compilers.csv`.

**xeon48** (Xeon 8559C)

| Operation | gcc 13.3 | gcc 14.2 | gcc 16.2 | clang 18.1 | clang 23.1 |
|---|---:|---:|---:|---:|---:|
| area | 5.2 (0.93) | 5.3 (0.95) | 5.6 | 4.4 (0.80) | 4.5 (0.81) |
| centroid | 8.8 (1.05) | 8.5 (1.01) | 8.4 | 10.9 (1.30) | 10.9 (1.31) |
| convex hull | 220 (0.99) | 215 (0.97) | 222 | 225 (1.02) | 223 (1.01) |
| point in polygon | 117 (0.94) | 123 (1.00) | 123 | 90.0 (0.73) | 87.6 (0.71) |
| intersection | 789 (1.41) | 575 (1.03) | 559 | 555 (0.99) | 546 (0.98) |
| buffer 0.1 | 2,718 (0.99) | 2,737 (1.00) | 2,748 | 2,815 (1.02) | 2,698 (0.98) |
| join, 1 thread | 2,079 (1.38) | 1,509 (1.00) | 1,506 | 1,522 (1.01) | 1,428 (0.95) |
| join, 48 threads, N = 1,000,000 | 788 (1.20) | 640 (0.98) | 656 | 649 (0.99) | 620 (0.94) |

**e5** (Xeon E5-1620 v3)

| Operation | gcc 13.3 | gcc 14.2 | gcc 16.2 | clang 18.1 | clang 23.1 |
|---|---:|---:|---:|---:|---:|
| area | 9.9 (0.91) | 10.1 (0.92) | 10.9 | 11.0 (1.01) | 11.0 (1.01) |
| centroid | 14.1 (1.14) | 12.6 (1.02) | 12.4 | 15.9 (1.27) | 15.7 (1.26) |
| convex hull | 263 (1.02) | 264 (1.02) | 259 | 265 (1.02) | 262 (1.01) |
| point in polygon | 117 (0.90) | 130 (1.00) | 130 | 142 (1.09) | 128 (0.98) |
| intersection | 929 (1.29) | 747 (1.04) | 721 | 774 (1.07) | 731 (1.01) |
| buffer 0.1 | 3,844 (1.01) | 3,837 (1.01) | 3,814 | 3,909 (1.03) | 3,902 (1.02) |
| join, 1 thread | 2,766 (1.25) | 2,227 (1.01) | 2,204 | 2,436 (1.11) | 2,181 (0.99) |
| join, 8 threads, N = 1,000,000 | 5,673 (1.21) | 4,677 (1.00) | 4,671 | 5,006 (1.07) | 4,669 (1.00) |

**spark** (arm64, ten fast cores)

| Operation | gcc 13.3 | gcc 14.2 | gcc 16.2 | clang 18.1 | clang 23.1 |
|---|---:|---:|---:|---:|---:|
| area | 3.2 (0.92) | 3.2 (0.92) | 3.5 | 3.2 (0.93) | 3.5 (1.00) |
| centroid | 4.7 (0.96) | 4.7 (0.98) | 4.8 | 4.7 (0.98) | 4.5 (0.94) |
| convex hull | 162 (1.04) | 165 (1.06) | 156 | 154 (0.98) | 167 (1.07) |
| point in polygon | 69.6 (1.18) | 57.4 (0.98) | 58.8 | 67.4 (1.15) | 62.6 (1.06) |
| intersection | 382 (1.02) | 383 (1.02) | 376 | 385 (1.02) | 369 (0.98) |
| buffer 0.1 | 1,911 (1.02) | 1,922 (1.03) | 1,866 | 1,881 (1.01) | 1,879 (1.01) |
| join, 1 thread | 930 (1.00) | 915 (0.99) | 926 | 981 (1.06) | 943 (1.02) |
| join, 10 threads, N = 1,000,000 | 1,114 (1.03) | 1,093 (1.01) | 1,086 | 1,153 (1.06) | 1,123 (1.03) |

- **On x86, gcc 13 is slow for the intersection and the join.** gcc 14 and gcc 16 take 17 % to 29 % less time. The difference between gcc 14 and gcc 16 is 4 % or less.
- **On arm64, the compiler changes these operations by 6 % or less.**
- No compiler is fastest for each operation. On x86, clang makes centroid 26 % to 31 % slower. On xeon48, clang makes point in polygon 27 % to 29 % faster.
- All builds give the same checksums. No build has a library call to `fmin` or `fmax` (section 8.8).
- **Load.** The first NaN test in `parse_polygon` read each value into a local variable, tested it, and stored it, in one loop. gcc 13 compiled this loop badly: on xeon48, with the high glibc trim threshold, load took 37.7 ms with the test and 8.1 ms without it. clang 18 took 9.6 ms with the test. The current code copies the values first, and then tests them in a second loop. gcc then takes 9.0 to 10.4 ms.
- To use a different compiler, give `--cc` to `zc`, for example `zc build join.zc --release --cc clang ...`.

### 8.10 Native buffer is faster, with the GEOS result

- `zenc-native` buffer takes 0.16× to 0.20× the GEOS time and 0.15× to 0.18× the Rust `geo` time. One polygon takes approximately 17 µs (m4pro), 19 µs (spark), 28 µs (xeon48), 34 µs (xeon96), 38 µs (e5) or 44 µs (orin).
- The checksum is the same as the GEOS checksum in all 13 digits: `2.737669721551e+05` at N = 100,000.
- A test compares 35,643 cases with GEOS: random star polygons with 64, 12 and 5 vertices at 12 distances, and a square with a slot. The star radius is 0.5 to 1. The distances are 0.001 to 20 outward and 0.001 to 0.6 inward. The largest relative area error is 3.5e-15 (Mac and Linux). The number of rings and the number of vertices agree in each case.
- In 20,585 cases the raw curve crosses itself, in 3,231 cases the result is empty, and in 137 cases it has more than one shell.
- The benchmark uses only distance 0.1. The time for negative distances was not measured.
- This agreement is by design: the raw offset curve follows the GEOS code step by step (section 10.2). The difference is in the next step. GEOS makes a general noded graph and polygons from it. `buffer.zc` walks along one curve.
- The first version took 34 µs for each polygon on the Mac (M4 Max). The raw curve has approximately 405 edges, and most of the time went to the search for crossings. A bucket sort in place of a heap sort, and a scan without an unpredictable branch, decreased the time to 23 µs.
- As with intersection, a part of the difference comes from less work: no robust predicates and no output geometry object. The rings stay in scratch buffers. A curve that touches itself without a crossing gives an error. This did not occur in the data.

### 8.11 Corrections after the measurements

All tables of times show the current code. These corrections came after the first runs of the project.

- **Contacts.** `intersect` examined only the vertices when the boundaries met without a proper crossing. An edge can pass through the other polygon between two contacts. Then the result was wrong, for example touches for two bars that make a plus sign. In a test with shapes on a grid, 224 of 4,000 pairs were wrong. Now each edge is cut at its contacts, and each piece is examined. In the current test, 0 of 6,000 pairs are wrong.
- **Shared slanted edges.** On arm64, the compiler used a fused multiply-add in the orientation test. A point equal to the end of an edge then did not give 0. For 3,139 of 10,000 pairs of triangles with a shared edge, the Mac gave an error, not touches. Now all 10,000 pairs give touches.
- **Map coordinates.** The area formula multiplied the full coordinates. Near (500000, 4500000), a polygon with a radius of 10 m had a relative area error of up to 1.4e-5. The formula now uses x relative to the first vertex. The largest error in the test is 2.6e-15 relative to GEOS, for area, intersection and buffer.
- **Speed.** The earlier and the current code ran in turn on each machine, 3 rounds each. Area is slower. The probable cause is that each edge needs more additions. The other operations changed by 2 % or less on xeon96 and e5:

  | Change of the time, N = 10,000 / N = 100,000 | Mac | xeon96 | e5 |
  |---|---:|---:|---:|
  | area | +14 % / +1 % | +17 % / +18 % | +4 % / +6 % |
  | intersection | 0 % / * | +1 % / +1 % | 0 % / 0 % |
  | buffer | +6 % / * | −1 % / +1 % | 0 % / 0 % |
  | join, one thread, N = 100,000 | +1 % | 0 % | 0 % |

  \* Not reliable: the Mac was in use (load average 9 to 31), and the current code was 4 % to 10 % faster. The other machines do not show this.
- **Linux.** All tests pass on xeon96 (gcc 13.3) and e5 (gcc 11.4), and with gcc 13.3 in an Ubuntu 24.04 container on arm64.
- All checksums of section 6 are the same with the current code.

### 8.12 Spatial predicates: the algorithm makes the difference, not the language

`bench-relate.sh` compares `relate/` (section 10.3) with GEOS 3.15.1 and with the Rust crate `geo` 0.33.1. All three programs read the same file, and give the same checksum for every row. They take turns: 3 rounds, with 2 warm-up passes and 10 timed passes each. A value is the median. The machines are m4pro, the Xeon 8559C (xeon48), e5, orin and spark, on 2026-12-21, with the compilers of section 5. No other work ran on them (section 6).

The polygons are stars with random radius. "Prepared" includes the time to prepare: 1,000 calls for each prepared polygon. For `geo`, each row uses the fastest public function: the `Intersects` and `Contains` traits, or else `relate`.

**Time of Zen C ÷ time of GEOS.** Lowest and highest value of the five machine types; less than 1 is faster than GEOS.

| Workload | Operation | 10 vertices | 100 vertices | 1,000 vertices | 10,000 vertices |
|---|---|--:|--:|--:|--:|
| polygon-polygon | intersects | 0.22 to 0.34 | 0.39 to 0.5 | 0.4 to 0.55 | 0.4 to 0.7 |
| polygon-polygon | contains | 0.33 to 0.53 | 0.37 to 0.49 | 0.3 to 0.53 | 0.28 to 0.67 |
| polygon-polygon | touches | 0.22 to 0.32 | 0.4 to 0.49 | 0.41 to 0.54 | 0.43 to 0.7 |
| polygon-polygon | relate | 0.3 to 0.4 | 0.39 to 0.48 | 0.37 to 0.51 | 0.32 to 0.47 |
| line-polygon | intersects | 0.32 to 0.43 | 0.46 to 0.5 | 0.57 to 0.7 | 0.58 to 0.83 |
| line-polygon | crosses | 0.46 to 0.56 | 0.34 to 0.43 | 0.46 to 0.58 | 0.52 to 0.57 |
| line-polygon | relate | 0.38 to 0.51 | 0.43 to 0.5 | 0.52 to 0.58 | 0.44 to 0.56 |
| polygon-points | contains | 0.2 to 0.43 | 0.23 to 0.51 | 0.25 to 0.8 | 0.25 to 0.95 |
| polygon-points prepared | contains | 0.71 to 0.87 | 0.59 to 0.65 | 0.44 to 0.54 | 0.36 to 0.43 |
| polygon-small | intersects | 0.26 to 0.31 | 0.34 to 0.37 | 0.37 to 0.62 | 0.52 to 0.69 |
| polygon-small prepared | intersects | 0.6 to 0.75 | 0.47 to 0.66 | 0.32 to 0.45 | 0.23 to 0.26 |
| polygon-small prepared | contains | 0.71 to 0.92 | 0.65 to 0.87 | 0.53 to 0.7 | 0.52 to 0.58 |
| polygon-small prepared | relate | 0.36 to 0.44 | 0.39 to 0.5 | 0.44 to 0.51 | 0.42 to 0.51 |

**Time of Zen C ÷ time of Rust `geo`.**

| Workload | Operation | 10 vertices | 100 vertices | 1,000 vertices | 10,000 vertices |
|---|---|--:|--:|--:|--:|
| polygon-polygon | intersects | 0.89 to 1 | 0.075 to 0.12 | 0.0068 to 0.013 | 0.0019 to 0.0039 |
| polygon-polygon | contains | 0.047 to 0.083 | 0.014 to 0.02 | 0.0058 to 0.0069 | 0.0015 to 0.0018 |
| polygon-polygon | touches | 0.046 to 0.074 | 0.027 to 0.037 | 0.011 to 0.013 | 0.0039 to 0.0046 |
| polygon-polygon | relate | 0.15 to 0.23 | 0.089 to 0.12 | 0.17 to 0.21 | 0.39 to 0.55 |
| line-polygon | intersects | 1.3 to 1.7 | 0.1 to 0.15 | 0.015 to 0.027 | 0.001 to 0.0019 |
| line-polygon | crosses | 0.19 to 0.27 | 0.072 to 0.094 | 0.079 to 0.11 | 0.097 to 0.14 |
| line-polygon | relate | 0.27 to 0.39 | 0.13 to 0.17 | 0.19 to 0.25 | 0.44 to 0.63 |
| polygon-points | contains | 2.5 to 4.9 | 1.2 to 2.9 | 0.9 to 3.1 | 0.79 to 3.1 |
| polygon-points prepared | contains | 0.063 to 0.089 | 0.072 to 0.1 | 0.12 to 0.16 | 0.072 to 0.083 |
| polygon-small | intersects | 0.99 to 1.2 | 0.24 to 0.37 | 0.2 to 0.36 | 0.28 to 0.43 |
| polygon-small prepared | intersects | 0.064 to 0.089 | 0.065 to 0.1 | 0.065 to 0.093 | 0.045 to 0.05 |
| polygon-small prepared | contains | 0.093 to 0.13 | 0.094 to 0.14 | 0.17 to 0.24 | 0.19 to 0.21 |
| polygon-small prepared | relate | 0.16 to 0.24 | 0.17 to 0.28 | 0.4 to 0.54 | 0.41 to 0.46 |

- **`relate/` is faster than GEOS in all groups on these machines**, usually 1.8 to 2.6 times, with the same results. The nearest value is 0.95, for unprepared points in a polygon with 10,000 vertices on orin.
- **Rust `geo` is faster for one point in one polygon.** Zen C takes 1.2 to 4.9 times as long, except on the Xeon with 1,000 vertices or more (0.79 to 0.9). It is also faster for some `intersects` calls with 10 vertices (up to 1.7 times). It has a small special function for these types, and the general engine has more work before it starts. For large geometries `geo` is much slower, because some of its functions compare all pairs of edges.
- **Memory.** For the 48,000 polygons with 10 vertices and 24,000 lines, the peak on xeon48 is 71 MB for Zen C, 45 MB for GEOS and 33 MB for `geo`. Each small `Geom` has four allocations with spare room. For 10,000 vertices it is 59 MB, 74 MB and 29 MB.

**Is Zen C itself faster than C++ or Rust? No.** `bench-relate/kernel/` has one function, the ray-crossing count with the orientation filter, written line by line in the three languages. This is an older run (2026-12-20). It gives the lowest time of 5 rounds, in ms for 2,000 points and a ring with 10,000 edges:

| | Zen C | C++ | Rust | Rust without bounds checks |
|---|--:|--:|--:|--:|
| xeon48, gcc 13.3 | 49.7 | 49.8 | | |
| xeon48, clang 18 (Rust: LLVM 22) | 40.3 | 40.0 | 40.7 | 40.2 |
| e5, gcc 11.4 | 39.1 | 40.3 | | |
| e5, clang (Rust: LLVM 23) | 37.0 | 36.7 | 35.0 | 33.9 |

With the same compiler family, the three languages are within 3 % on xeon48, and within 9 % on e5. The change from gcc to clang makes more difference: 24 % on xeon48. This is as expected: Zen C becomes C, and the same compilers make the machine code. So the speed against GEOS and `geo` comes from the algorithm and the data layout: flat arrays, one scratch memory for all calls, no object for each node, and contacts inside one geometry only where they can change the result.

### 8.13 Batch calls scale over threads

`bench-batch.sh` runs the same pairs with the same number of threads in three programs: `rel_batch`, GEOS with one context for each thread, and Rust `geo` with scoped threads. Each thread takes every T-th block of pairs. A value is the median of 3 rounds with 5 timed passes. All checksums are the same, for each program and number of threads.

**xeon192** (192 vCPUs, Xeon 8559C), in ms, on 2026-12-21, with gcc 16.2:

| Operation | Vertices | Pairs | Program | 1 thr. | 2 thr. | 4 thr. | 8 thr. | 16 thr. | 32 thr. | 64 thr. | 128 thr. | 192 thr. | Best gain |
|---|--:|--:|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| intersects | 10 | 400,000 | zenc | 126 | 63.3 | 32.0 | 16.2 | 8.6 | 5.1 | 4.4 | 6.4 | 8.5 | ×29 |
| intersects | 10 | 400,000 | geos | 466 | 249 | 125 | 62.7 | 31.8 | 16.7 | 10.1 | 10.9 | 11.5 | ×46 |
| intersects | 10 | 400,000 | geo | 133 | 67.1 | 33.6 | 17.0 | 8.8 | 5.2 | 4.8 | 9.2 | 11.8 | ×28 |
| relate | 10 | 400,000 | zenc | 436 | 218 | 110 | 55.5 | 28.1 | 14.9 | 9.3 | 10.4 | 11.0 | ×47 |
| relate | 10 | 400,000 | geos | 1,286 | 642 | 321 | 161 | 81.2 | 41.7 | 23.0 | 20.5 | 17.6 | ×73 |
| relate | 10 | 400,000 | geo | 1,981 | 995 | 500 | 249 | 180 | 157 | 140 | 108 | 85.1 | ×23 |
| intersects | 100 | 100,000 | zenc | 251 | 127 | 63.7 | 32.2 | 16.6 | 9.1 | 6.3 | 7.6 | 9.4 | ×40 |
| intersects | 100 | 100,000 | geos | 527 | 267 | 134 | 67.4 | 34.2 | 17.8 | 10.7 | 10.4 | 11.7 | ×51 |
| intersects | 100 | 100,000 | geo | 2,436 | 1,219 | 610 | 305 | 154 | 77.5 | 75.1 | 64.6 | 55.2 | ×44 |
| relate | 100 | 100,000 | zenc | 836 | 418 | 210 | 106 | 53.2 | 27.3 | 15.4 | 13.5 | 14.3 | ×62 |
| relate | 100 | 100,000 | geos | 1,813 | 910 | 454 | 228 | 114 | 58.0 | 30.7 | 24.9 | 20.4 | ×89 |
| relate | 100 | 100,000 | geo | 6,989 | 3,559 | 1,772 | 911 | 454 | 733 | 528 | 342 | 320 | ×22 |
| intersects | 1,000 | 4,000 | zenc | 88.4 | 44.5 | 22.5 | 11.5 | 6.3 | 4.1 | 4.6 | 6.9 | 9.5 | ×22 |
| intersects | 1,000 | 4,000 | geos | 173 | 95.6 | 53.2 | 28.5 | 16.2 | 10.3 | 8.4 | 10.9 | 14.2 | ×21 |
| intersects | 1,000 | 4,000 | geo | 8,040 | 4,027 | 2,029 | 1,019 | 527 | 278 | 266 | 205 | 202 | ×40 |
| relate | 1,000 | 4,000 | zenc | 1,225 | 613 | 308 | 155 | 78.8 | 40.4 | 29.4 | 30.6 | 29.4 | ×42 |
| relate | 1,000 | 4,000 | geos | 3,260 | 1,632 | 821 | 412 | 210 | 108 | 79.3 | 67.6 | 67.5 | ×48 |
| relate | 1,000 | 4,000 | geo | 6,834 | 3,426 | 1,715 | 858 | 444 | 262 | 174 | 150 | 129 | ×53 |
| intersects | 10,000 | 200 | zenc | 60.1 | 30.4 | 15.7 | 8.6 | 5.4 | 4.9 | 4.9 | 6.8 | 9.1 | ×12 |
| intersects | 10,000 | 200 | geos | 124 | 64.8 | 32.6 | 16.5 | 10.5 | 8.6 | 7.5 | 8.8 | 11.6 | ×16 |
| intersects | 10,000 | 200 | geo | 19,558 | 9,859 | 5,108 | 2,745 | 1,695 | 1,101 | 910 | 737 | 742 | ×27 |
| relate | 10,000 | 200 | zenc | 6,068 | 3,076 | 1,567 | 828 | 485 | 307 | 268 | 189 | 190 | ×32 |
| relate | 10,000 | 200 | geos | 17,885 | 9,041 | 4,653 | 2,540 | 1,567 | 1,025 | 811 | 529 | 528 | ×34 |
| relate | 10,000 | 200 | geo | 13,009 | 6,532 | 3,271 | 1,649 | 871 | 472 | 377 | 277 | 271 | ×48 |

- **Zen C is the fastest program in each row, for each number of threads.** GEOS takes 1.2 to 3.9 times as long.
- **Rust `geo` is near for `intersects` with 10 vertices:** 1.02 to 1.09 times the Zen C time with 1 to 64 threads. In all other rows it takes at least 1.4 times as long.
- Up to 32 threads, the time of `relate` with 1,000 vertices or less decreases almost in proportion. More threads than processor cores help less, because two vCPUs share one core.
- **Too many threads cost time when the batch is short.** 400,000 `intersects` calls take 4.4 ms with 64 threads and 8.5 ms with 192. `rel_batch` limits the threads only for small batches (one for each 10,000 units of work).
- With 10,000 vertices there are only 200 pairs, so some threads wait for others.

### 8.14 Conclusion

- A GEOS binding in Zen C is one `include` line and approximately 100 lines of wrappers. It is as fast as the Rust binding.
- Native Zen C geometry code is as fast as C, because it is C. A simple native intersection, with a grid index and threads, joins a million polygons in under a second on one cloud machine. It is near Rust `geo` and faster than GEOS for simple operations, on all machines.
- Zen C has no bounds checks and no compile-time memory safety. Thus the speed comes with the risks of C. Rust `geo` has the same speed with full safety.
- The Zen C compiler is new. The port found five bugs. Three gave an error or a warning at compile time. Two could give a wrong result without a message. All but one are corrected (section 11).

## 9. How the binding works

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

## 10. How the native port works

`native.zc` has the same five algorithms as hare-geo's `native/native.ha`. There are two differences: the area uses x relative to the first vertex, and the centroid of a ring with area 0 is the middle of its envelope (not NaN).

- A polygon is a pointer to interleaved x, y values and a length: `struct Polygon { p: f64*; len: usize; }`. The loops index the pointer. There are no bounds checks, as in C.
- `parse_polygon` and `parse_point` return `Result<Polygon>` and `Result<Point>`. A wrong byte order, geometry type, ring count or length gives `Err`.
- The WKB reader reads each `f64` with `memcpy`. At `-O3`, clang makes one load instruction for each read (`ldr d0, [x0, x1]` on arm64).
- The convex hull sorts the points with `sort_points`. This is a copy of the quicksort in Zen C's `std/sort.zc`, with a `point_lt` function for the comparison. The compiler inlines the comparison. Section 11 tells why the code does not use `std/sort.zc` directly.

### 10.1 Intersection and relation

`overlay.zc` intersects two simple polygons (no holes, no self-intersection). It is based on the Greiner-Hormann clipping algorithm, with the entry and exit labels of Foster, Hormann and Popa (2019), and with the envelope short cut of the GEOS OverlayNG code.

1. If the envelopes do not meet, the polygons are disjoint.
2. Only the edges inside the common envelope are tested. A sweep over the edges, sorted by minimum x, finds the crossings. With more than 256 vertices in the two polygons together, the sweep goes along the longer side of the common envelope.
3. Each crossing is inserted into both rings and labeled entry or exit.
4. The result rings are traced from the entry nodes. The intersection of two simple polygons has no holes.
5. Without crossings, a point-in-polygon test gives within, contains or disjoint. If the boundaries only meet, each edge is cut at its contacts. The side of each piece then gives touches, within or contains.
6. If the boundaries meet and the interiors cross, the result is `Err`. The caller decides.

The function returns the area and the relation. It uses one scratch buffer that grows and is used again, so a join makes no allocation for each pair. See [`examples/intersection.zc`](examples/intersection.zc).

Time for one pair with 34,000 vertices in each polygon and a jagged north-south border (Mac, in use, 2026-12-20, one run):

| Pair | Before | Now |
|---|--:|--:|
| Neighbours with a common border | 5.8 s to 11.1 s | 10 ms |
| Polygons that overlap | 2.8 s to 5.9 s | 4 ms |

The earlier code always sorted along x, so almost all border edges were compared with each other.

### 10.2 Buffer

`buffer.zc` makes the buffer of a simple polygon for a positive (outward) or negative (inward) distance, with round joins and 8 segments for each quarter circle. These are the GEOS defaults. The method is the raw offset curve with a winding-number filter (Chen and McMains, 2005). Clipper2 (offset, then a union with the NonZero fill rule) and GEOS (depth labels) use the same idea.

1. The curve is on the outer side of the polygon for a positive distance, and on the inner side for a negative distance. The raw offset curve is made exactly as in GEOS 3.15.1 (`OffsetCurveBuilder`, `OffsetSegmentGenerator`, `BufferInputLineSimplifier`): the same vertex order, side rule, simplification tolerance (1 % of the distance), arc steps and snap distances. Thus the curve has the same vertices as the GEOS curve.
2. The raw curve crosses itself at concave corners and in narrow inlets. On the inner side, it crosses itself at narrow necks. A sweep over the curve edges, sorted by minimum x, finds the crossings.
3. The buffer is the region that the curve goes around at least once. At the leftmost vertex, the outside has winding 0. Each crossing changes the winding by +1 or −1. Thus one walk along the curve gives the winding on the right side of each piece.
4. The pieces with winding 0 on the right side are the boundary. The program links them into rings: shells, and a hole where a bay closes. A negative distance can divide a polygon into more than one shell.
5. If the curve touches itself without a proper crossing, the function returns `Err`.

A negative distance can remove the polygon. Then the result has area 0 and no rings. The winding filter finds most of these cases. Three tests from GEOS find the others, because a curve that turns fully inside out can keep its orientation:

- The envelope is narrower than 2 times the distance.
- The distance is larger than the inradius of a triangle.
- The ring has fewer than 9 points, and no point of its curve is at the buffer distance from the ring.

The function returns the area and the number of rings. The rings are in the scratch buffers. A distance of 0, NaN or infinity gives `Err`. See [`examples/buffer_zone.zc`](examples/buffer_zone.zc).

### 10.3 Spatial predicates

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

[`examples/predicates.zc`](examples/predicates.zc) is a full program. `relate/batch.zc` runs many pairs on threads, as in [`examples/geofence.zc`](examples/geofence.zc). `out[i]` is the result for `as[i]` and `bs[i]`, and is the same for every number of threads. The last argument is the largest number of threads; small batches use fewer.

```zc
import "relate/batch.zc"

rel_batch(REL_INTERSECTS, as, bs, n, NULL, out, NULL, 8);
rel_prepared_batch(REL_CONTAINS, p, bs, n, NULL, out, NULL, 8);
```

The results are those of the unprepared C API of GEOS 3.15.1 on Linux, also its errors. The tests compare each call in both argument orders:

| Test | Pairs | Equal results | Mismatches |
|---|--:|--:|--:|
| GEOS and JTS test files, and hand-written cases | 4,735 | 197,858 | 0 |
| Random pairs | 80,000,000 | 3,359,959,492 | 0 |
| Random pairs with NaN and infinity | 16,000,000 | 628,801,708 | 0 |
| Large random pairs (30 to 179 vertices in each ring) | 2,000,000 | 83,999,004 | 0 |

The table is from the code of phase 8. The changes after it have their own runs, also without a mismatch: 98,000,000 pairs for phase 9, 24,500,000 for phase 10, and 10,000,000 from a clean clone of the final code (seed 99). Each call runs with and without a prepared geometry. The random pairs ran on four Linux machines: `farm.sh 80000000 501`, `farm.sh 16000000 502 --nonfinite` and `farm.sh 2000000 503 --big`. In 1,028,338 of the pairs with NaN, GEOS refuses to build one of the two geometries, and so does `relate`.

There is one planned difference, in 49,604 of the results: where GEOS 3.15.1 stops with a segmentation fault ([libgeos #1594](https://github.com/libgeos/geos/issues/1594)), `relate` returns an error. [`PLAN.md`](PLAN.md) has the design and the sources. [`tests/parity/known.md`](tests/parity/known.md) has the decisions.

The method is RelateNG by Martin Davis, from the JTS Topology Suite ([`relate/LICENSE-JTS.txt`](relate/LICENSE-JTS.txt)).

## 11. Zen C findings

### 11.1 The compiler repository

The results in this report used `zc` from `Zuhaitz-dev/zenc-lang`. That repository has no new commits since 2026-10-25. The development continues in [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc), and zenc-geo now needs that compiler. With the older compiler, `tests/test_batch.zc` fails, because `@thread_local` on a global has no effect there.

The two compilers were compared at commit `2b23e31a`:

| Check | Result |
|---|---|
| GEOS and JTS test files (Mac) | 197,858 equal results, 0 mismatches |
| 11,000,000 random pairs (xeon96) | 0 mismatches |
| 1,000,000 random pairs (Mac) | 294 mismatches, the same with the two compilers. They come from GEOS on the Mac ([`known.md`](tests/parity/known.md)) |
| Time, new compiler / older compiler, 59 operations (xeon96) | 0.985 to 1.029, median 1.00. All checksums are equal |

The tables in the other sections were not measured again.

### 11.2 Open: the generic sort cannot sort a struct ([#685](https://github.com/zenc-lang-ce/zenc/issues/685))

- `std/sort.zc` compares elements with `<`. Zen C lets a struct define `lt`, and in normal code `a < b` then calls `lt`. In `sort`, the generated C compares two structs, and the C compiler stops with "invalid operands to binary expression".
- Workaround: `native.zc` has `sort_points`, a copy of the std quicksort that calls `point_lt`.
- Program: `docs/zc-findings/generic_sort_ignores_lt.zc`.

### 11.3 Corrected in `zenc-lang-ce/zenc`

The links go to the reports in the older repository, which have a small program for each problem.

| Problem in the older compiler | Report |
|---|---|
| A local without a type, set from a C function, could get the type of a variable in a different function. **This could give a wrong result without a message.** | [#555](https://github.com/Zuhaitz-dev/zenc-lang/issues/555) |
| A local dropped `const` from the type of its value. | [#556](https://github.com/Zuhaitz-dev/zenc-lang/issues/556) |
| An `include` in an imported file was not found, if the output was in a different directory. | [#557](https://github.com/Zuhaitz-dev/zenc-lang/issues/557) |
| `ZC_ROOT` did not set the location of the standard library, but the documentation said so. | [#558](https://github.com/Zuhaitz-dev/zenc-lang/issues/558) |
| `@thread_local` on a global had no effect, and all threads shared the variable. **This could give a wrong result without a message.** The thread sanitizer found it in `relate/`. | [#559](https://github.com/Zuhaitz-dev/zenc-lang/issues/559) |
| `(i64)-1` became `i64 - 1`, and the C compiler stopped. | Not reported |

### 11.4 Other points

- `zc` does not know C typedefs from a header, for example `GEOSGeometry`. It warns for each use. A `zenc.json` file with a `c_types` list stops the warnings (section 9).
- The type of a comparison of two SIMD vectors is `bool` for `zc`. Give the local a type and use a cast: `let m: i64x2 = (i64x2)(a < b);`.
- `zc` warns if a function gets a pointer to a local array and its result goes into a global, also if the result does not point into the array. `bench.zc` has its path on the heap for this reason. From version 0.6, these warnings will be errors.
- Zen C's `Time::now` gives milliseconds only. `bench.zc` uses `clock_gettime` from C directly.

## 12. Reproduce the results

### 12.1 Requirements

- macOS or Linux, on arm64 or x86_64.
- A C compiler (clang or gcc) and `make`, to build `zc`.
- GEOS 3.15.1 with `libgeos_c` and `geos-config`.
- The `zenc` repository, next to this directory.
- Optional, for the comparisons with Rust: Rust 1.85 or later with `cargo`. `run.sh` also needs the `hare-geo` repository, next to this directory.

### 12.2 Get the code

1. Clone the repositories into one directory. `hare-geo` is optional:

   ```sh
   git clone https://github.com/zenc-lang-ce/zenc.git
   git clone https://github.com/mraad/hare-geo.git
   git clone <this repository> zenc-geo
   ```

2. Build the Zen C compiler:

   ```sh
   git -C zenc checkout 071746b2
   git -C zenc apply ../zenc-geo/docker/zenc-685-686.patch
   make -C zenc
   ```

`run.sh` uses `../zenc/zc` and `../hare-geo`. To use other paths, set the `ZC` and `HARE_GEO` environment variables. If `cargo` or `hare-geo` is not there, `run.sh` prints a message and leaves out the Rust programs. If `cargo` is not there, `bench-relate.sh` and `bench-batch.sh` do the same. To select the programs, set `IMPLS`: for example `IMPLS="zenc-geos zenc-native"` for `run.sh`, or `IMPLS="zenc geos"` for the other two. `run.sh` needs `zenc-geos` or `rust-geos` in the list, for the checksums. In `bench-batch.sh`, `IMPLS` only selects or leaves out `geo`.

### 12.3 Install GEOS

- **macOS:** `brew install geos`.
- **Linux:** Ubuntu 24.04 has GEOS 3.12. To use 3.15.1, build it from source into your home directory:

  ```sh
  curl -LO https://download.osgeo.org/geos/geos-3.15.1.tar.bz2
  tar xjf geos-3.15.1.tar.bz2
  cmake -S geos-3.15.1 -B geos-build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=$HOME/.local/geos-3.15.1
  cmake --build geos-build -j 16 && cmake --install geos-build
  export PATH=$HOME/.local/geos-3.15.1/bin:$PATH LD_LIBRARY_PATH=$HOME/.local/geos-3.15.1/lib
  export PKG_CONFIG_PATH=$HOME/.local/geos-3.15.1/lib/pkgconfig
  ```

### 12.4 Run the tests

1. Go to the `zenc-geo` directory.
2. Run the tests:

   ```sh
   ./tests.sh
   ```

3. Make sure that each test file ends with `0 test(s) failed`.
4. Make sure that the last two lines start with `examples: 7 programs give the expected output` and `join: geos, native and raster agree`. The join test needs `python3`.

### 12.5 Run the benchmark

1. Do a quick check with 1 round, 3 passes and 1,000 polygons:

   ```sh
   ./run.sh 1 3 1000
   ```

2. Make sure that the last line is `all checksums agree`.
3. Run the full benchmark (3 rounds, 10 passes, N = 10,000 and N = 100,000):

   ```sh
   ./run.sh
   ```

4. Read the results in `results.csv`. To print the tables of section 6, run `python3 docs/summarize.py results.csv`. To print the tables of section 7, give it one argument for each machine type: `python3 docs/summarize.py results-m4pro.csv results-xeon48.csv+results-xeon96.csv results-e5.csv results-orin.csv results-spark.csv`. A `+` joins two files of one machine type.

### 12.6 Run the join benchmark

1. Run `run.sh` once. It builds the data generator and makes `data/100000`.
2. Make the data for 1,000,000 polygons (1 GB):

   ```sh
   mkdir -p data/1000000
   target/gen 1000000 1000000 data/1000000
   ```

3. Build the join program:

   ```sh
   ../zenc/zc build join.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o join-zenc
   ```

4. Run the join benchmark. Give a name for the machine and the number of threads:

   ```sh
   ./join.sh mac 16 > join.csv
   ```

5. Make sure that the exit status is 0. If two methods give a different total area, `join.sh` prints `CHECKSUM MISMATCH` and the exit status is 1. The relation counts and all error messages go to standard error.

`join-zenc` compares the total area with the sum of the polygon areas. If they are different, it prints an error and the exit status is 1. This occurs if a polygon is outside the tiles: the tiles cover only the positions that the generator uses.

The generator uses `sin` and `cos` from the C library. macOS and glibc give different last bits, so the data files are not the same on macOS and Linux. To get the same 1,000,000 checksum on all machines, the runs used the Mac file on each machine (SHA-256 `97d8e8b3fc533472d9453a613eee154af4c9bcc546a5e577af959f5c13460a1f`). The N = 10,000 and N = 100,000 checksums are the same on all machines without this.

`dist.sh` compares the SHA-256 of the file on all machines, and stops if one is different. To run one join on more than one machine, see `dist.sh` and `docs/index.html`, section 6.

### 12.7 Run the examples

The folder `examples/` has six small programs with simple shapes, and one program for real data. [`examples/README.md`](examples/README.md) explains each program and its output.

| Program | What it shows | Needs GEOS |
|---|---|---|
| [`measure.zc`](examples/measure.zc) | Reads a polygon from WKB. Gives the area, the centroid, the hull area, and point in polygon. | No |
| [`intersection.zc`](examples/intersection.zc) | Gives the relation, the common area and the result ring of two simple polygons. Shows an input that gives an error. | No |
| [`buffer_zone.zc`](examples/buffer_zone.zc) | Makes a buffer with a positive and a negative distance. One polygon becomes two, then none. | No |
| [`predicates.zc`](examples/predicates.zc) | Makes a polygon with a hole. Compares it with points, lines and a polygon: the predicates, the DE-9IM matrix and a pattern. | No |
| [`geofence.zc`](examples/geofence.zc) | Finds which of 10,000 positions are in a zone, with a prepared geometry and threads. | No |
| [`geos_wkt.zc`](examples/geos_wkt.zc) | Calls GEOS: WKT input and output, an intersection, and an error message. | Yes |
| [`pip/pip.zc`](examples/pip/pip.zc) | Finds the polygon of each point: 27,742 time zone polygons and 10,000 points, or your data. Compares each result with GEOS. | Yes |

1. Go to the `zenc-geo` directory.
2. Run a program. These commands need only `zc` and a C compiler:

   ```sh
   mkdir -p target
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
   ```

3. Run the program that needs GEOS:

   ```sh
   ../zenc/zc run examples/geos_wkt.zc -q -o target/geos_wkt $(geos-config --cflags) $(geos-config --clibs)
   ```

[`examples/expected.txt`](examples/expected.txt) has the output of all programs. `tests/test_examples.sh` compares the programs with it.

To use a module in your own program, import it with the path from your file: `import "../zenc-geo/relate/relate.zc"`. One program can import all modules. The relations of `overlay.zc` have names that start with `OV_`. Those of `relate/` start with `REL_`.

### 12.8 Use Docker

`docker/Dockerfile` makes an image for Linux on x86-64 and arm64. It has gcc 16.2, GEOS 3.15.1 and the corrected `zc` (section 5), all built with that gcc. With the image, you do not need steps 12.2 (except this repository) and 12.3. This image has no Rust, so the scripts leave out the Rust programs. Step 4 adds Rust.

1. Go to the `zenc-geo` directory.
2. Build the image:

   ```sh
   docker build -t zenc-geo docker
   ```

3. Run the tests, or one of the benchmark scripts, on the files of this directory:

   ```sh
   docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/zenc-geo" zenc-geo ./tests.sh
   ```

4. To compare with the Rust programs, get `hare-geo` (step 12.2). Then build and use the image with Rust 1.100.1:

   ```sh
   docker build -t zenc-geo:rust --target rust docker
   docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/zenc-geo" -v "$PWD/../hare-geo:/hare-geo:ro" zenc-geo:rust ./run.sh
   ```

The tests pass in the image on xeon96, xeon48, xeon192, e5, an NVIDIA Jetson AGX Orin (arm64), an NVIDIA DGX Spark (arm64) and a Mac. The container does not change the times: on xeon192, the same program took 0.99× to 1.02× the time outside Docker, for each operation of section 6 at N = 10,000. The Linux rows of sections 6, 7, 8.8, 8.9, 8.12 and 8.13 come from the image. For the distributed join, the program of the image ran on the host with the libraries of the image.

## 13. Project layout

| Path | Contents |
|---|---|
| `geos.zc` | GEOS binding: `include <geos_c.h>` and checked wrappers. |
| `native.zc` | Native Zen C port: WKB read, area, centroid, convex hull, point in polygon. |
| `overlay.zc` | Native intersection and relation of two simple polygons (section 10.1). |
| `buffer.zc` | Native buffer of a simple polygon by a positive or negative distance (section 10.2). |
| `relate/` | The spatial predicates (section 10.3). `relate/wkb.zc` reads WKB of all 2D types. |
| `tests/test_wkb.zc` | Tests for the WKB reader: GEOS gives the same geometry, and bad bytes give an error. |
| `tests/test_relate.zc`, `tests/test_robust.zc`, `tests/test_batch.zc` | Tests for the spatial predicates, their arithmetic and the batch calls. |
| `tests/parity/` | Comparison of `relate/` with GEOS: test files, random pairs, and `farm.sh` for more than one machine. |
| `join.zc` | Polygon and tile join: GEOS, native and raster methods, threads and shards (section 8.8). |
| `records.zc` | Reads the data file with `mmap`, and times the passes. Used by `bench.zc` and `join.zc`. |
| `minmax.h` | Minimum and maximum: a comparison on x86, `fmin` and `fmax` on arm64. The orientation test, without fused multiply-add. |
| `bench.zc` | Benchmark program for `zenc-geos` and `zenc-native`. |
| `tests/test_native.zc` | Tests for the native port. |
| `tests/test_geos.zc` | Tests for the binding, and GEOS against the native port (also 3,000 random intersection pairs, 6,000 pairs on a grid, 35,643 buffers, and map coordinates). |
| `tests/test_overlay.zc` | Tests for the native intersection and the relations. |
| `tests/test_together.zc` | Test that one program can import `relate/`, `overlay.zc` and `buffer.zc`. |
| `tests/test_buffer.zc` | Tests for the native buffer: closed-form area, hole, negative distance, bad input. |
| `examples/` | Programs that show how to use the modules (section 12.7), their output, and a guide. `examples/pip/` is the point in polygon analysis. |
| `tests/test_examples.sh` | Runs the examples and compares their output with `examples/expected.txt`. |
| `tests/test_join.sh` | Runs the three join methods on 2,000 polygons and compares the area and the counts. |
| `tests.sh` | Runs all tests. |
| `docker/` | Image with gcc 16.2, GEOS and `zc` (section 12.8), and the correction for the compiler issues #685 and #686. |
| `gen.zc` | Makes the data files for `run.sh` and `join.sh`. |
| `run.sh` | Builds, generates data, runs the implementations, compares checksums. The Rust programs are optional. |
| `bench-relate.sh`, `bench-relate.zc`, `bench-relate/` | Benchmark of the predicates with GEOS and Rust `geo`, and one kernel in three languages (section 8.12). |
| `bench-batch.sh`, `bench-batch.zc` | Benchmark of batch calls on threads (section 8.13). |
| `join.sh` | Runs the join benchmark on one machine and compares the checksums. |
| `dist.sh` | Runs one join on more than one machine over `ssh`. |
| `zenc.json` | Tells `zc` that the GEOS C types are C types. |
| `results-*.csv` | Raw results of the runs in section 6. `results-join.csv` and `results-dist.csv` have the join runs of section 8.8. A name such as `xeon48-fmin-round1` is a test of a different setting: `fmin` or a comparison, the raster cell, or the number of threads (`scale`). `results-relate-*.csv` and `results-kernel.csv` have the runs of section 8.12, and `results-batch-*.csv` those of section 8.13. `results-compilers.csv` has the compiler runs of section 8.9. |
| `docs/summarize.py` | Prints the tables of section 6 from one results file, or the tables of section 7 from one argument for each machine type. |
| `docs/relate_table.py`, `docs/batch_table.py` | Print the tables of sections 8.12 and 8.13. |
| `docs/index.html` | Reference page for the intersection, the join and `dist.sh` (Simplified Technical English). |
| `docs/zc-findings/` | A small program that shows the open Zen C compiler problem of section 11.2. |

## 14. Limits

- **Not the same machine as hare-geo.** Do not compare the times in this README with the hare-geo tables.
- **Different C compilers.** Apple clang compiles the Zen C output on the Mac, and gcc on Linux. Rust uses LLVM on all machines. On Linux, the native comparison measures gcc against LLVM as much as Zen C against Rust.
- **Other work on the machines.** On m4pro, two system services used approximately one core during the runs. The one-thread benchmarks use one of the 14 cores. The join with 14 threads had to share that core.
- **Virtual machines.** xeon96, xeon48 and xeon192 are virtual machines. Their vCPUs share host hardware with other guests. No run was pinned to one CPU on any machine. On spark, the runs could use only the ten fast cores, except the join with 20 threads and the distributed join.
- **No bounds checks.** `zenc-native` is not safe code in the Rust sense. An index error is not found at run time.
- **Synthetic data.** Real data has holes, multipolygons and very different vertex counts.
- **Not measured:** memory use of the benchmark in section 6. The join at N = 1,000,000 used a maximum of 2.83 GB of memory on m4pro.
- **Native intersection and buffer.** They handle only simple polygons without holes. They have no robust predicates. The buffer makes only round joins. If boundaries meet at a vertex or along an edge, they can return an error.
- **The intersection can be slow for some large polygons.** The sweep compares most edge pairs if most edges overlap along the longer side of the common box. Also, polygons that touch at thousands of separate points need a search of the whole ring for each point.
- **`relate/` takes coordinates or little-endian WKB, not WKT.** Z, M and SRID are not supported. Longitude and latitude are plane coordinates: an edge is a straight line in degrees.
- **Shapes on a grid give many errors.** In the test with shapes that share grid vertices and edges, the native intersection refused 2,428 of 6,000 pairs (2,507 in the x86_64 test). It gave a result for only 67 overlapping pairs. The native buffer by 0.5 refused 607 of 2,000 shapes. No result was wrong. For data such as building footprints or parcels, use GEOS when the native code returns an error.
- **Load numbers.** All load rows in section 6 use the `mmap` reader and include the test for NaN and infinity. The numbers in section 8.4 for the glibc trim threshold come from an earlier version without that test.
- **Versions.** Zen C is before version 1.0. The language, the standard library and the compiler can change.

## 15. License

This project uses the MIT License. See [`LICENSE`](LICENSE).
