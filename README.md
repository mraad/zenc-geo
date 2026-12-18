# zenc-geo

> **This is an experiment.** It is not a library for production use. It adds the Zen C language to the [hare-geo](https://github.com/mraad/hare-geo) experiment: how fast is 2D geometry code in Zen C, compared with Rust and with GEOS? The results apply to three machines and one synthetic data set.

## 1. Summary

This project compares four implementations of the same geometry operations:

| Implementation | Language | Geometry engine |
|---|---|---|
| `rust-geo` | Rust | `geo` 0.33 crate. Pure Rust. hare-geo's program, unchanged. |
| `rust-geos` | Rust | `geos` 11.3 crate → GEOS C library 3.15.1. hare-geo's program, unchanged. |
| `zenc-geos` | Zen C | `geos.zc` → GEOS C library 3.15.1. |
| `zenc-native` | Zen C | Small native port in `native.zc`. Pure Zen C. |

The main results:

1. **The binding adds almost no cost.** `zenc-geos` takes 0.92× to 1.01× the `rust-geos` time on all three machines, with two exceptions: area on e5 (1.09× to 1.11×) and load at N = 10,000 on Linux (1.4×, see 4). One Mac value (0.77×) is not reliable (section 6.1).
2. **Native Zen C is near Rust `geo`, and faster for simple loops.** For area, centroid and point in polygon, `zenc-native` takes 0.43× to 1.05× the Rust time. As in hare-geo, the cause is less work for each vertex, not faster code (section 8.2).
3. **Convex hull is near Rust.** `zenc-native` takes 0.81× to 1.15× the Rust time. The comparison is inlined, as in Rust and Mojo. Hare needed 6.7× because its sort calls a function pointer.
4. **On Linux, load measures the glibc allocator.** At N = 10,000, `zenc-native` load takes 3.4× to 3.6× the Rust time on both Linux machines. The cause is page faults: glibc gives the freed memory back to the operating system after each pass. With a higher glibc trim threshold, the Zen C time decreases from 3.54 ms to 0.95 ms. On the Mac, load is the same speed as Rust (1.00×).
5. **Native Zen C is faster than GEOS** for all five native operations on all three machines: 0.07× to 0.79× the GEOS time.
6. **Zen C needs no binding layer.** One line, `include <geos_c.h>`, makes the full GEOS C API available. Hare needs one declaration for each function.
7. **The compiler has problems.** The port found three `zc` bugs (section 11). Each has a workaround, and none changes a result.

## 2. Terms

| Term | Meaning |
|---|---|
| Zen C | A systems programming language that compiles to C. Its compiler, `zc`, writes C code and then calls a C compiler (here clang or gcc). The tests used `zc` at commit `c754b389`: upstream `main` (`b3f550e9`) plus three fixes for macOS tests and the standard library. None of these files is used by zenc-geo. |
| GEOS | A C++ library for 2D geometry. It supplies a C API, `libgeos_c`. PostGIS, QGIS and Shapely use it. |
| `geo` | The main pure-Rust geometry crate from the georust project. |
| hare-geo | The parent experiment. It compares Rust, Hare, Mojo and Inko on the same operations. |
| WKB | Well-Known Binary. A standard binary format for geometry. |
| Pass | One run of one operation over all polygons in the data set. |
| Checksum | One number from each pass, for example the sum of all areas. It shows that two implementations calculate the same result. |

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
| intersection of polygon *i* and *i*+1 | sum of areas | ✔ | ✔ | ✔ | — |
| buffer 0.1 | sum of areas | ✔ | ✔ | ✔ | — |

The native port does not have intersection or buffer, for the same reason as in hare-geo: these operations need robust overlay algorithms.

## 4. Method

The method is the same as in hare-geo:

1. The data generator from hare-geo makes the data with a fixed seed. Each polygon is star-shaped and has 64 vertices. There are 1,000,000 points in total.
2. Each program loads the data files into memory.
3. Each program does 2 warm-up passes, then 10 timed passes of each operation. It records the median time and the minimum time.
4. `run.sh` repeats this three times (three rounds). The result tables show the median of the three round medians.
5. `run.sh` compares each checksum with the `rust-geos` checksum. The tolerance is 1e-9 (relative). For intersection, it is 1e-6. For `geo` buffer, it is 1e-3. If one checksum is different, `run.sh` stops with a non-zero exit code.

Conditions:

- All programs use one thread.
- The Rust programs are hare-geo's programs. `run.sh` builds them from hare-geo with `--release`, fat LTO and one codegen unit. The build output goes into `zenc-geo/target`. hare-geo is not changed.
- The Zen C program is built with `zc build --release`. This gives `-O3` to the C compiler. There is no LTO and no `-march=native`.

## 5. Machines

| Name | CPU | System | C compiler for the Zen C output | Notes |
|---|---|---|---|---|
| Mac | Apple M4 Max (arm64) | macOS, bare metal | Apple clang | GEOS 3.15.1 from Homebrew. |
| xeon96 | Intel Xeon Platinum 8559C (x86_64), 96 vCPUs | Ubuntu 24.04, KVM virtual machine (cloud) | gcc 13.3 | GEOS 3.15.1 built from source with gcc. |
| e5 | Intel Xeon E5-1620 v3, 3.5 GHz (x86_64, 2014), 8 threads | Ubuntu 22.04, bare metal | gcc 11.4 | GEOS 3.15.1 built from source with gcc. |

- All three machines used GEOS 3.15.1 and `zc` at commit `c754b389`.
- Rust: 1.100 on all machines (1.100.1 on xeon96, 1.100.0 on e5).
- The data files are the same on all machines. The generator uses a fixed seed.
- All checksums agree on all three machines (`run.sh` prints `all checksums agree`).

The results are not comparable with the tables in hare-geo. hare-geo used a different machine (an Arch Linux virtual machine on Apple silicon).

## 6. Results

Time in ms for one pass. Lower is better. Each value is the median of three round medians. The raw data is in `results-mac.csv`, `results-xeon96.csv` and `results-e5.csv`.

### 6.1 Mac

**N = 10,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 0.512 | 7.3 | 6.7 | 0.513 |
| area | 0.343 | 0.414 | 0.384 | 0.316 |
| centroid | 0.774 | 5.72 | 5.8 | 0.519 |
| convex hull | 15.5 | 43.9 | 43.8 | 17.9 |
| point in polygon | 75.1 | 117 | 117 | 65.6 |
| intersection | 271 | 688 | 664 | — |
| buffer 0.1 | 1261 | 969 | 947 | — |

**N = 100,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 6.26 | 69.3 | 69.8 | 6.21 |
| area | 4.84 | 6.19 | 6.13 | 4.9 |
| centroid | 7.63 | 54.9 | 54.5 | 5.83 |
| convex hull | 150 | 539 | 413 | 171 |
| point in polygon | 74.9 | 257 | 250 | 66.7 |
| intersection | 2509 | 6535 | 6401 | — |
| buffer 0.1 | 11442 | 8942 | 8933 | — |

Note: convex hull through GEOS at N = 100,000 on the Mac is not reliable. In rounds 2 and 3, the `rust-geos` median was 578 ms and 539 ms, but the minimum was 424 ms and 429 ms. The Mac was in use for other work during these rounds. In round 1, `rust-geos` took 411 ms and `zenc-geos` took 413 ms.

### 6.2 xeon96

**N = 10,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 0.998 | 12.6 | 17.6 | 3.56 |
| area | 0.668 | 0.867 | 0.867 | 0.523 |
| centroid | 1.91 | 10.2 | 10.3 | 0.975 |
| convex hull | 28.2 | 85 | 84.9 | 27.1 |
| point in polygon | 127 | 200 | 202 | 131 |
| intersection | 466 | 1355 | 1356 | — |
| buffer 0.1 | 2154 | 2293 | 2294 | — |

**N = 100,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 36.2 | 179 | 180 | 35.9 |
| area | 6.79 | 8.72 | 8.73 | 5.19 |
| centroid | 19.1 | 102 | 103 | 9.74 |
| convex hull | 283 | 850 | 851 | 272 |
| point in polygon | 132 | 469 | 471 | 138 |
| intersection | 4676 | 13611 | 13594 | — |
| buffer 0.1 | 21601 | 23004 | 22970 | — |

### 6.3 e5

**N = 10,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 2.12 | 17.5 | 25.1 | 7.09 |
| area | 1.23 | 2.34 | 2.55 | 0.961 |
| centroid | 2.56 | 15.1 | 15.2 | 1.44 |
| convex hull | 32.2 | 95.9 | 95.8 | 26.9 |
| point in polygon | 125 | 213 | 212 | 110 |
| intersection | 476 | 1433 | 1423 | — |
| buffer 0.1 | 2258 | 2530 | 2527 | — |

**N = 100,000: time in ms for one pass**

| Operation | rust-geo | rust-geos | zenc-geos | zenc-native |
|---|---:|---:|---:|---:|
| load (WKB) | 64.9 | 279 | 280 | 66 |
| area | 17.1 | 23.3 | 25.8 | 9.44 |
| centroid | 29.5 | 152 | 152 | 12.7 |
| convex hull | 324 | 956 | 958 | 262 |
| point in polygon | 129 | 514 | 520 | 114 |
| intersection | 4772 | 14140 | 14315 | — |
| buffer 0.1 | 22426 | 25296 | 25405 | — |

## 7. Ratios

A value of 1× means the same speed. A value below 1× means that Zen C is faster. Each cell shows Mac / xeon96 / e5.

### 7.1 Binding: zenc-geos ÷ rust-geos

| Operation | N = 10,000 | N = 100,000 |
|---|---|---|
| load (WKB) | 0.92 / 1.39 / 1.44 | 1.01 / 1.00 / 1.00 |
| area | 0.93 / 1.00 / 1.09 | 0.99 / 1.00 / 1.11 |
| centroid | 1.01 / 1.01 / 1.00 | 0.99 / 1.01 / 1.00 |
| convex hull | 1.00 / 1.00 / 1.00 | 0.77* / 1.00 / 1.00 |
| point in polygon | 0.99 / 1.01 / 1.00 | 0.97 / 1.00 / 1.01 |
| intersection | 0.97 / 1.00 / 0.99 | 0.98 / 1.00 / 1.01 |
| buffer 0.1 | 0.98 / 1.00 / 1.00 | 1.00 / 1.00 / 1.00 |

\* Not reliable. See the note in section 6.1.

### 7.2 Native: zenc-native ÷ rust-geo

| Operation | N = 10,000 | N = 100,000 |
|---|---|---|
| load (WKB) | 1.00 / 3.57 / 3.35 | 0.99 / 0.99 / 1.02 |
| area | 0.92 / 0.78 / 0.78 | 1.01 / 0.76 / 0.55 |
| centroid | 0.67 / 0.51 / 0.56 | 0.76 / 0.51 / 0.43 |
| convex hull | 1.15 / 0.96 / 0.84 | 1.14 / 0.96 / 0.81 |
| point in polygon | 0.87 / 1.03 / 0.88 | 0.89 / 1.05 / 0.89 |

### 7.3 Native: zenc-native ÷ rust-geos (GEOS)

| Operation | N = 10,000 | N = 100,000 |
|---|---|---|
| load (WKB) | 0.07 / 0.28 / 0.40 | 0.09 / 0.20 / 0.24 |
| area | 0.76 / 0.60 / 0.41 | 0.79 / 0.59 / 0.40 |
| centroid | 0.09 / 0.10 / 0.10 | 0.11 / 0.10 / 0.08 |
| convex hull | 0.41 / 0.32 / 0.28 | 0.32 / 0.32 / 0.27 |
| point in polygon | 0.56 / 0.65 / 0.52 | 0.26 / 0.29 / 0.22 |

## 8. Findings

### 8.1 The Zen C binding adds almost no cost

- `zenc-geos` takes 0.92× to 1.01× the `rust-geos` time on all three machines. Most values are 0.97× to 1.01×.
- Area on e5 is the exception: 1.09× to 1.11×. Area is the fastest GEOS call (approximately 230 ns on this machine). The extra cost is approximately 25 ns for each call. hare-geo found a similar extra cost for area (10%). The experiment did not examine the cause.
- Load at N = 10,000 on Linux is the other exception (1.39× and 1.44×). See section 8.4.
- For heavy operations, the time is in GEOS. The calling language has no measurable effect.

### 8.2 Native Zen C is near Rust, and does less work for each vertex

- Area, centroid and point in polygon take 0.43× to 1.05× the Rust `geo` time.
- These are the same loops as in hare-geo. The `geo` functions do more work: the `geo` area shifts each coordinate by the first coordinate, and the `geo` centroid and point-in-polygon functions accept all geometry types and test boundary cases (hare-geo section 8.6). Thus a value below 1× does not show that Zen C makes faster code than Rust.
- Zen C compiles to C. The loops index a raw pointer, and there are no bounds checks. The result is the same code that a C programmer writes.
- For each area and centroid cell, the ratio on the two Linux machines (0.43× to 0.78×) is lower than on the Mac (0.67× to 1.01×). On Linux, gcc compiles the Zen C output; on the Mac, clang does. The experiment did not test whether the compiler is the cause.

### 8.3 Convex hull is near Rust

- `zenc-native` convex hull takes 0.81× to 1.15× the Rust time.
- The sort compares points with a small function. The C compiler inlines it into the sort (examined in the Mac binary: `sort_points` has no call to `point_lt`).
- Compare hare-geo: Hare takes 6.7× the Rust time, because its sort calls the compare function through a pointer.
- Zen C's own generic sort (`std/sort.zc`) cannot sort a struct (section 11.1). The port uses a copy of the same quicksort for points.

### 8.4 On Linux, load measures the allocator

Load parses all polygons and then frees them. Each pass allocates 10,000 or 100,000 blocks of approximately 1 KB.

- On both Linux machines at N = 10,000, `zenc-native` load takes 3.4× to 3.6× the Rust time. `zenc-geos` load takes 1.4× the `rust-geos` time.
- The cause is the glibc allocator. When the freed memory is at the top of the heap, glibc gives it back to the operating system. The next pass then gets page faults when it uses the memory again.
- A test on xeon96 at N = 10,000 confirms this. With the glibc tunable `glibc.malloc.trim_threshold=268435456`:

  | Implementation | Load, default (ms) | Load, higher trim threshold (ms) |
  |---|---:|---:|
  | zenc-native | 3.54 | 0.95 |
  | zenc-geos | 17.7 | 12.6 |
  | rust-geo | 1.03 | 1.04 |
  | rust-geos | 12.5 | 12.7 |

- At N = 100,000, Rust load is also slow on xeon96: 36 ms, 36× its N = 10,000 time. `zenc-native` load is also 36 ms, and 10.0 ms with the higher trim threshold. This fits page faults in both languages at N = 100,000, and the ratio is 1×. The Rust page faults at N = 100,000 were not measured: xeon96 went offline during that test.
- Why Rust avoids the page faults at N = 10,000 is not known. In a small C test, to free a large block first (this raises glibc's dynamic trim threshold) did not remove the page faults.
- macOS has a different allocator. On the Mac, load is the same speed as Rust at both sizes.
- The benchmark keeps the default allocator settings, because real programs use them.

### 8.5 A prepared geometry has a fixed cost

The result from hare-geo section 8.5 is also true here. At N = 100,000, each polygon has only 10 test points, and GEOS spends most of the point-in-polygon time to prepare each polygon. `zenc-native` takes 0.52× to 0.65× the GEOS time at N = 10,000, and 0.22× to 0.29× at N = 100,000.

### 8.6 The machines

- The Mac is the fastest for each operation. One thread is in use, and the M4 Max has very fast single cores.
- xeon96 takes 1.7× to 2.6× the Mac time for most operations. xeon96 is a virtual machine. Its CPU is a server CPU, made for many threads, not for one fast thread.
- e5, a 2014 desktop CPU without a virtual machine, is near xeon96: its GEOS times are 1.0× to 1.6× the xeon96 times at N = 100,000, and 2.7× for area.

### 8.7 Conclusion

- A GEOS binding in Zen C is one `include` line and approximately 100 lines of wrappers. It is as fast as the Rust binding.
- Native Zen C geometry code is as fast as C, because it is C. It is near Rust `geo` and faster than GEOS for simple operations, on all three machines.
- Zen C has no bounds checks and no compile-time memory safety. Thus the speed comes with the risks of C. Rust `geo` has the same speed with full safety.
- The Zen C compiler is new. The port found three bugs in a small program. Each bug gave an error or a warning at compile time, not a wrong result.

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

`native.zc` has the same five algorithms as hare-geo's `native/native.ha`, line for line.

- A polygon is a pointer to interleaved x, y values and a length: `struct Polygon { p: f64*; len: usize; }`. The loops index the pointer. There are no bounds checks, as in C.
- `parse_polygon` and `parse_point` return `Result<Polygon>` and `Result<Point>`. A wrong byte order, geometry type, ring count or length gives `Err`.
- The WKB reader reads each `f64` with `memcpy`. At `-O3`, clang makes one load instruction for each read (`ldr d0, [x0, x1]` on arm64).
- The convex hull sorts the points with `sort_points`. This is a copy of the quicksort in Zen C's `std/sort.zc`, with a `point_lt` function for the comparison. The compiler inlines the comparison. Section 11 tells why the code does not use `std/sort.zc` directly.

## 11. Zen C findings

The port found three problems in `zc` (commit `c754b389`). Each has a workaround. The folder `docs/zc-findings/` has a small program for each problem.

### 11.1 The generic sort cannot sort a struct

- `std/sort.zc` compares elements with the C operators `<` and `>`. C does not define these operators for a struct.
- Zen C lets a struct define `lt`. In normal code, `a < b` then calls `lt`. In the body of a generic function, it does not: the generated C compares two structs, and the C compiler stops with "invalid operands to binary expression".
- If the struct also defines `gt`, `zc` does not make the `sort` instance at all ("call to undeclared function 'sort__P'").
- Workaround: `native.zc` has `sort_points`, a copy of the std quicksort that calls `point_lt`.
- Program: `docs/zc-findings/generic_sort_ignores_lt.zc`.

### 11.2 A local can get the wrong type from a C function

- A local without a type, set from a C function that a header declares, can get the type of a `Result<T>` instance. This occurs when the program uses `Result<T>` anywhere.
- Example: in the repro program, `let r = thing_flag(...)` gets the type `Result<int>`, not `int`. The comparison `r == 0` then calls `Result__int32_t__Eq__eq`, which does not exist, and the C compiler stops.
- In `geos.zc`, the same problem occurred for `GEOSPreparedContains_r` and `GEOSGetCentroid_r`.
- Workaround: give the type: `let r: char = GEOSPreparedContains_r(...)`.
- Program: `docs/zc-findings/inferred_c_return_becomes_result.zc`.

### 11.3 A local drops `const`

- `let p = f()`, where `f` returns `const T*`, gives `T* p` in the generated C. The C compiler warns that the assignment discards the qualifier.
- Workaround: give the type: `let p: const T* = f()`.
- Program: `docs/zc-findings/inferred_type_drops_const.zc`.

### 11.4 Other points

- `zc` does not know C typedefs from a header, for example `GEOSGeometry`. It warns for each use. A `zenc.json` file with a `c_types` list stops the warnings (section 9).
- Zen C's `Time::now` gives milliseconds only. `bench.zc` uses `clock_gettime` from C directly.

## 12. Reproduce the results

### 12.1 Requirements

- macOS or Linux, on arm64 or x86_64.
- A C compiler (clang or gcc) and `make`, to build `zc`.
- GEOS 3.15.1 with `libgeos_c` and `geos-config`.
- Rust 1.85 or later with `cargo`.
- The `zenc-lang` and `hare-geo` repositories, next to this directory.

### 12.2 Get the code

1. Clone the three repositories into one directory:

   ```sh
   git clone https://github.com/Zuhaitz-dev/zenc-lang.git
   git clone https://github.com/mraad/hare-geo.git
   git clone <this repository> zenc-geo
   ```

2. Build the Zen C compiler:

   ```sh
   git -C zenc-lang checkout b3f550e9
   make -C zenc-lang
   ```

   The results used commit `c754b389`, on the branch `fix/macos-test-runner-and-stdlib` of `mraad/zenc-lang`. It is `b3f550e9` plus three fixes, to the test scripts, `std/sync.zc` and `std/sys/info.zc`. zenc-geo does not use these files.

`run.sh` uses `../zenc-lang/zc` and `../hare-geo`. To use other paths, set the `ZC` and `HARE_GEO` environment variables.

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

4. Read the results in `results.csv`. To print the tables of section 6, run `python3 docs/summarize.py results.csv`.

## 13. Project layout

| Path | Contents |
|---|---|
| `geos.zc` | GEOS binding: `include <geos_c.h>` and checked wrappers. |
| `native.zc` | Native Zen C port: WKB read, area, centroid, convex hull, point in polygon. |
| `bench.zc` | Benchmark program for `zenc-geos` and `zenc-native`. |
| `tests/test_native.zc` | Tests for the native port. |
| `tests/test_geos.zc` | Tests for the binding, and GEOS against the native port. |
| `tests.sh` | Runs the tests. |
| `run.sh` | Builds, generates data, runs the four implementations, compares checksums. |
| `zenc.json` | Tells `zc` that the GEOS C types are C types. |
| `results-*.csv` | Raw results of the runs in section 6. |
| `docs/summarize.py` | Prints the tables of section 7 from a results file. |
| `docs/zc-findings/` | Small programs that show the Zen C compiler problems of section 11. |

## 14. Limits

- **Not the same machine as hare-geo.** Do not compare the times in this README with the hare-geo tables.
- **Different C compilers.** Apple clang compiles the Zen C output on the Mac, and gcc on Linux. Rust uses LLVM on all machines. On Linux, the native comparison measures gcc against LLVM as much as Zen C against Rust.
- **The Mac was in use.** Other work ran on the Mac during parts of its run. One value is not reliable (section 6.1).
- **Virtual machine.** xeon96 is a virtual machine. Its vCPUs share host hardware with other guests. No run was pinned to one CPU on any machine.
- **No bounds checks.** `zenc-native` is not safe code in the Rust sense. An index error is not found at run time.
- **Synthetic data.** Real data has holes, multipolygons and very different vertex counts.
- **Not measured:** SIMD, spatial index joins, multithreading and memory use.
- **Versions.** Zen C is before version 1.0. The language, the standard library and the compiler can change.

## 15. License

This project uses the MIT License. See [`LICENSE`](LICENSE).
