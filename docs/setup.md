# Set up and run

This document tells how to install the tools, run the tests, run the benchmarks and use the examples.

**Contents:** [1. Requirements](#1-requirements) · [2. Get the code](#2-get-the-code) · [3. Install GEOS](#3-install-geos) · [4. Run the tests](#4-run-the-tests) · [5. Run the benchmark](#5-run-the-benchmark) · [6. Run the join benchmark](#6-run-the-join-benchmark) · [7. Run the examples](#7-run-the-examples) · [8. Use Docker](#8-use-docker) · [9. Settings](#9-settings) · [10. Run a distributed join](#10-run-a-distributed-join) · [11. Troubleshooting](#11-troubleshooting) · [12. Stay in sync with the compiler](#12-stay-in-sync-with-the-compiler)

If you have Docker, go to section [8](#8-use-docker). Docker gives you the same versions as the measurements.

## 1. Requirements

- macOS or Linux, on arm64 or x86_64.
- A C compiler (clang or gcc) and `make`, to build `zc`.
- GEOS 3.15.1 with `libgeos_c` and `geos-config`.
- The `zenc` repository, next to this directory.
- Optional, for the comparisons with Rust: Rust 1.85 or later with `cargo`. `run.sh` also needs the `hare-geo` repository, next to this directory.

## 2. Get the code

1. Clone the repositories into one directory. `hare-geo` is optional:

   ```sh
   git clone https://github.com/zenc-lang-ce/zenc.git
   git clone https://github.com/mraad/hare-geo.git
   git clone https://github.com/mraad/zenc-geo.git
   ```

2. Build the Zen C compiler:

   ```sh
   git -C zenc checkout 071746b2
   git -C zenc apply ../zenc-geo/docker/zenc-685-686.patch
   make -C zenc
   ```

`run.sh` uses `../zenc/zc` and `../hare-geo`. To use other paths, set the `ZC` and `HARE_GEO` environment variables. If `cargo` or `hare-geo` is not there, `run.sh` prints a message and leaves out the Rust programs. If `cargo` is not there, `bench-relate.sh` and `bench-batch.sh` do the same. To select the programs, set `IMPLS`: for example `IMPLS="zenc-geos zenc-native"` for `run.sh`, or `IMPLS="zenc geos"` for the other two. `run.sh` needs `zenc-geos` or `rust-geos` in the list, for the checksums. In `bench-batch.sh`, `IMPLS` only selects or leaves out `geo`.

## 3. Install GEOS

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

## 4. Run the tests

1. Go to the `zenc-geo` directory.
2. Run the tests:

   ```sh
   ./tests.sh
   ```

3. Make sure that each test file ends with `0 test(s) failed`.
4. Make sure that the last two lines start with `examples: 7 programs give the expected output` and `join: geos, native and raster agree`. The join test needs `python3`.

GitHub Actions runs the same tests in the Docker image for each pull request and each change of `main` (`.github/workflows/tests.yml`).

## 5. Run the benchmark

1. Do a quick check with 1 round, 3 passes and 1,000 polygons:

   ```sh
   ./run.sh 1 3 1000
   ```

2. Make sure that the last line is `all checksums agree`.
3. Run the full benchmark (3 rounds, 10 passes, N = 10,000 and N = 100,000):

   ```sh
   ./run.sh
   ```

4. Read the results in `results.csv`. To print the tables of section [3 of benchmarks.md](benchmarks.md#3-times), run `python3 docs/summarize.py results.csv`. To print the tables of section [4 of benchmarks.md](benchmarks.md#4-ratios), give it one argument for each machine type: `python3 docs/summarize.py results-m4pro.csv results-xeon48.csv+results-xeon96.csv results-e5.csv results-orin.csv results-spark.csv`. A `+` joins two files of one machine type.

## 6. Run the join benchmark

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

To run one method by itself, use `./join-zenc <geos|native|raster> <data_dir> <threads> <reps> [lo hi]`. `lo` and `hi` select a range of polygons.

`join-zenc` compares the total area with the sum of the polygon areas. If they are different, it prints an error and the exit status is 1. This occurs if a polygon is outside the tiles: the tiles cover only the positions that the generator uses.

The generator uses `sin` and `cos` from the C library. macOS and glibc give different last bits, so the data files are not the same on macOS and Linux. To get the same 1,000,000 checksum on all machines, the runs used the Mac file on each machine (SHA-256 `97d8e8b3fc533472d9453a613eee154af4c9bcc546a5e577af959f5c13460a1f`). The N = 10,000 and N = 100,000 checksums are the same on all machines without this.

`dist.sh` compares the SHA-256 of the file on all machines, and stops if one is different. To run one join on more than one machine, see section [10](#10-run-a-distributed-join).

## 7. Run the examples

The folder `examples/` has six small programs with simple shapes, and one program for real data. [`examples/README.md`](../examples/README.md) explains each program and its output.

| Program | What it shows | Needs GEOS |
|---|---|---|
| [`measure.zc`](../examples/measure.zc) | Reads a polygon from WKB. Gives the area, the centroid, the hull area, and point in polygon. | No |
| [`intersection.zc`](../examples/intersection.zc) | Gives the relation, the common area and the result ring of two simple polygons. Shows an input that gives an error. | No |
| [`buffer_zone.zc`](../examples/buffer_zone.zc) | Makes a buffer with a positive and a negative distance. One polygon becomes two, then none. | No |
| [`predicates.zc`](../examples/predicates.zc) | Makes a polygon with a hole. Compares it with points, lines and a polygon: the predicates, the DE-9IM matrix and a pattern. | No |
| [`geofence.zc`](../examples/geofence.zc) | Finds which of 10,000 positions are in a zone, with a prepared geometry and threads. | No |
| [`geos_wkt.zc`](../examples/geos_wkt.zc) | Calls GEOS: WKT input and output, an intersection, and an error message. | Yes |
| [`pip/pip.zc`](../examples/pip/pip.zc) | Finds the polygon of each point: 27,742 time zone polygons and 10,000 points, or your data. Compares each result with GEOS. | Yes |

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

[`examples/expected.txt`](../examples/expected.txt) has the output of all programs. `tests/test_examples.sh` compares the programs with it.

To use a module in your own program, import it with the path from your file: `import "../zenc-geo/relate/relate.zc"`. One program can import all modules. The relations of `overlay.zc` have names that start with `OV_`. Those of `relate/` start with `REL_`.

## 8. Use Docker

`docker/Dockerfile` makes an image for Linux on x86-64 and arm64. It has gcc 16.2, GEOS 3.15.1 and the corrected `zc` (section [2 of benchmarks.md](benchmarks.md#2-machines)), all built with that gcc. With the image, you need only this repository from section [2](#2-get-the-code), and you do not need section [3](#3-install-geos). This image has no Rust, so the scripts leave out the Rust programs. Step 4 of this procedure adds Rust.

1. Go to the `zenc-geo` directory.
2. Build the image:

   ```sh
   docker build -t zenc-geo docker
   ```

3. Run the tests, or one of the benchmark scripts, on the files of this directory:

   ```sh
   docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/zenc-geo" zenc-geo ./tests.sh
   ```

4. To compare with the Rust programs, get `hare-geo` (step [2](#2-get-the-code)). Then build and use the image with Rust 1.100.1:

   ```sh
   docker build -t zenc-geo:rust --target rust docker
   docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/zenc-geo" -v "$PWD/../hare-geo:/hare-geo:ro" zenc-geo:rust ./run.sh
   ```

The tests pass in the image on xeon96, xeon48, xeon192, e5, an NVIDIA Jetson AGX Orin (arm64), an NVIDIA DGX Spark (arm64) and a Mac. The container does not change the times: on xeon192, the same program took 0.99× to 1.02× the time outside Docker, for each operation of section [3 of benchmarks.md](benchmarks.md#3-times) at N = 10,000. The Linux rows of sections [3 of benchmarks.md](benchmarks.md#3-times), [4 of benchmarks.md](benchmarks.md#4-ratios), [5.8 of benchmarks.md](benchmarks.md#58-the-join-an-index-and-threads-help-a-raster-filter-does-not), [5.9 of benchmarks.md](benchmarks.md#59-a-newer-c-compiler-helps-on-x86), [5.12 of benchmarks.md](benchmarks.md#512-spatial-predicates-the-algorithm-makes-the-difference-not-the-language) and [5.13 of benchmarks.md](benchmarks.md#513-batch-calls-scale-over-threads) come from the image. For the distributed join, the program of the image ran on the host with the libraries of the image.

## 9. Settings

These environment variables change the scripts:

| Name | Default | Effect | Script |
|---|---|---|---|
| `ZC` | `../zenc/zc` | The Zen C compiler | All |
| `HARE_GEO` | `../hare-geo` | The source of the Rust programs | `run.sh` |
| `IMPLS` | All programs that are available | The programs to run | `run.sh`, `bench-relate.sh`, `bench-batch.sh` |
| `CAL` | `100000` | The number of polygons in the calibration run | `dist.sh` |
| `REMOTE_DIR` | `zenc-geo-bench/zenc-geo` | The `zenc-geo` directory on each remote machine, relative to the home directory | `dist.sh` |
| `HOSTS` | None | The `ssh` names of the remote machines | `tests/parity/farm.sh` |

These constants are in `join.zc`:

| Name | Value | Effect |
|---|--:|---|
| `TILE` | 0.5 | Side length of a tile |
| `CELL` | 0.25 | Side length of a raster cell. Smaller cells decide more disjoint pairs, but cost more time |
| `GRID` | 1.0 | Side length of an index cell. A tile must not be larger than an index cell |
| `BLOCK` | 64 | Number of polygons in one block of work for a thread |

## 10. Run a distributed join

**Caution:** Copy one `polys.bin` to all machines. Do not make the data on each machine. macOS and Linux give different last bits, and `dist.sh` stops if the files are different.

1. Set up `ssh` with keys for each remote machine.
2. Make the data for 1,000,000 polygons on one machine (section [6](#6-run-the-join-benchmark), step 2).
3. Copy `data/1000000/polys.bin` to the directory `~/zenc-geo-bench/zenc-geo/data/shared/` on each remote machine.
4. Build `join-zenc` in `~/zenc-geo-bench/zenc-geo` on each remote machine (section [6](#6-run-the-join-benchmark), step 3).
5. Run `dist.sh`. Give one argument for each machine, in the form `host:threads:data_dir`. Use `local` for this machine:

   ```sh
   ./dist.sh 1000000 native local:14:data/1000000 host1:48:data/shared host2:8:data/shared
   ```

6. Make sure that the counts and the checksum are the same as on one machine:

   ```text
   counts overlaps=14966121 raster_within=0 touches=0 raster_disjoint=0 failed=0 disjoint=535695 within=498184
   zenc-native-dist3,join,1000000,1162.976,353.566,1.750983239879e+06
   ```

The fourth value of the last line is the wall time of all shards, in ms. The fifth value is the join time of the slowest shard.

## 11. Troubleshooting

| Symptom | Cause | Correction |
|---|---|---|
| `failed=` is more than 0, and the exit status is 1 | Boundaries meet at a vertex or along an edge, and other edges cross. `intersect` refuses this input. | Examine the input. Use GEOS for this pair. |
| `dist: <node> has a different polys.bin` | The machines have different data files. | Copy one file to all machines. |
| `join: total area ... but the polygons have ...` | A pair failed, or a polygon is outside the tiles. | Use data from `gen.zc`, or change `make_tiles` in `join.zc`. |
| `dist: <node> failed in cal` or `failed in run` | The join on that machine failed. The next lines show its error output. | Correct the cause in those lines. |
| `CHECKSUM MISMATCH` from `join.sh` | Two methods gave different total areas. | Compare the lines that start with `counts`. |
| `error while loading shared libraries: libgeos_c` | GEOS is not in the library path. | Set `LD_LIBRARY_PATH` as in section [3](#3-install-geos). |
| `Unknown type ... (assuming external C struct)` | `zc` did not find `zenc.json`. | Run `zc` in the `zenc-geo` directory. |
| `ld: warning: reducing alignment of section __DATA,__common` on macOS | The Zen C standard library causes this warning. | No correction is necessary. The results do not change. |
| The times change much between two runs | Other programs use the processor. | Run `uptime` before the benchmark, and stop the other programs. |

## 12. Stay in sync with the compiler

Do all geometry work in `zenc-geo`. Get compiler updates from `main` of [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc), in the directory `../zenc`. Section [1 of zenc-notes.md](zenc-notes.md#1-the-compiler-repository) tells how the repositories are related.

- Do not use the branch `next/0.6`. It can stop programs that compile now.
- Do not use `Zuhaitz-dev/zenc-lang`. It is the older compiler.
- Correct a compiler problem in `zenc`, on a branch from `main`, and send the pull request to `zenc-lang-ce/zenc`.

The examples below start in the `zenc-geo` directory. The branch `local/fix-685-686` of `../zenc` holds the correction for [#685](https://github.com/zenc-lang-ce/zenc/issues/685) and [#686](https://github.com/zenc-lang-ce/zenc/issues/686). It is a local branch. If you do not have it, make it one time, from a clean `zenc` directory at the commit of section [2](#2-get-the-code):

```sh
git -C ../zenc switch -c local/fix-685-686 071746b2
git -C ../zenc apply --index "$PWD/docker/zenc-685-686.patch"
git -C ../zenc commit -m "Local correction for #685 and #686"
```

### Get an update

1. Look for new commits, and look at the state of the pull requests:

   ```sh
   git -C ../zenc fetch origin
   git -C ../zenc log --oneline 071746b2..origin/main
   for n in 700 697 699; do gh pr view $n -R zenc-lang-ce/zenc --json number,state,mergedAt; done
   ```

   If there are no new commits, stop here. Pull request 700 must be merged before 697. 697 corrects #686, and 699 corrects #685.

   **Caution:** Do not remove the correction before all three pull requests have the state `MERGED`. The state `CLOSED` without a `mergedAt` time means that the change was refused. Then keep the correction, and find out why.

2. Update the source of the compiler:
   - If one of the three pull requests is not merged, put the correction on the new `main`. If a part of the correction is already merged, a conflict can occur. Then keep the code of `main` for that part:

     ```sh
     git -C ../zenc rebase origin/main local/fix-685-686
     ```

   - If all three are merged, use `main` without the correction. Keep the local branch until the tests of step 4 pass:

     ```sh
     git -C ../zenc switch main
     git -C ../zenc merge --ff-only origin/main
     ```

3. Build the compiler and run the tests:

   ```sh
   make -C ../zenc
   ./tests.sh
   tests/parity/run.sh --exact-suite
   ```

4. Make sure that all tests pass and that the last line of the suite is `exact: ok` (it needs [blood-geo](https://github.com/mraad/blood-geo) in `../blood-geo`). If not, do not change the version. Find the cause first.

### Change the version

Do this only after the tests pass.

1. Write the new commit in `docker/Dockerfile` (all 40 characters), `README.md`, `CLAUDE.md` (two places), and sections [2](#2-get-the-code) and 12 of this document.
2. Update the correction for Docker:
   - If you still need it, write the patch again:

     ```sh
     git -C ../zenc diff origin/main local/fix-685-686 -- src > docker/zenc-685-686.patch
     ```

   - If all three pull requests are merged and the tests pass on `main` without the correction, remove the local branch (`git -C ../zenc branch -D local/fix-685-686`), the patch file, its lines in `docker/Dockerfile` and section [2](#2-get-the-code), and the text about it in `CLAUDE.md`, [`how-it-works.md`](how-it-works.md) and this section.
3. Build the Docker image and run the tests in it (section [8](#8-use-docker)).
4. Update the state in section [2 of zenc-notes.md](zenc-notes.md#2-open-the-generic-sort-cannot-sort-a-struct-685).
5. Do not change the commit in `benchmarks.md` until you measure again. It is the version of the measurements.
