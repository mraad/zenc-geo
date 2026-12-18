# zenc-geo

> **This is an experiment.** It is not a library for production use. It adds the Zen C language to the [hare-geo](https://github.com/mraad/hare-geo) experiment: how fast is 2D geometry code in Zen C, compared with Rust and with GEOS? The results apply to two machines and one synthetic data set.

## 1. Summary

This project compares four implementations of the same geometry operations:

| Implementation | Language | Geometry engine |
|---|---|---|
| `rust-geo` | Rust | `geo` 0.33 crate. Pure Rust. hare-geo's program, unchanged. |
| `rust-geos` | Rust | `geos` 11.3 crate → GEOS C library 3.15.1. hare-geo's program, unchanged. |
| `zenc-geos` | Zen C | `geos.zc` → GEOS C library 3.15.1. |
| `zenc-native` | Zen C | Small native port in `native.zc`. Pure Zen C. |

The main results:

<!-- SUMMARY -->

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

<!-- RESULTS -->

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

<!-- ZC-FINDINGS -->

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
   make -C zenc-lang
   ```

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

4. Read the results in `results.csv`. To print the tables of section 7, run `python3 docs/summarize.py results.csv`.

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
| `results-*.csv` | Raw results of the runs in section 7. |
| `docs/summarize.py` | Prints the tables of section 7 from a results file. |
| `docs/zc-findings/` | Small programs that show the Zen C compiler problems of section 11. |

<!-- LIMITS -->

## 15. License

This project uses the MIT License. See [`LICENSE`](LICENSE).
