# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

2D geometry in Zen C (area, centroid, hull, point in polygon, intersection, buffer, join, the ten OGC predicates), compared with GEOS 3.15.1 and Rust `geo`. It is an experiment, not a production library. `docs/setup.md` and `docs/how-it-works.md` have the full procedures and algorithms.

## Commands

Run everything from the repository root: `zc` reads `./zenc.json` (the GEOS C types) from the current directory. The compiler is `../zenc/zc` (override with `ZC`), at commit `071746b2` plus `docker/zenc-685-686.patch`. GEOS must be 3.15.1; the parity harness refuses other versions.

```sh
./tests.sh                              # all: zc test files, examples, join test

# One test file (output goes to target/, which must exist)
../zenc/zc run tests/test_overlay.zc --release -q -o target/test_overlay -I. $(geos-config --cflags) $(geos-config --clibs)

tests/test_examples.sh                  # examples against examples/expected.txt; UPDATE=1 accepts a planned change
tests/test_join.sh                      # geos, native and raster joins agree

tests/parity/run.sh --suite             # relate/ against GEOS: GEOS and JTS files, cases/*.txt
tests/parity/run.sh --fuzz 1000000 --seed 5    # random pairs; also --nonfinite, --big
tests/parity/run.sh --primitives 1000000       # robust arithmetic, bit for bit
tests/parity/repair.sh 60000 5          # validity and repair against GEOS; needs ../blood-geo
tests/parity/run.sh --self-test         # after a change to the harness itself

./run.sh 1 3 1000                       # quick benchmark; must end with "all checksums agree"
```

- Benchmarks: `run.sh`, `bench-relate.sh`, `bench-batch.sh`, `join.sh`. The Rust columns need `cargo`, and `run.sh` also needs `../hare-geo` (read only: never write there). `IMPLS="zenc-geos zenc-native" ./run.sh` leaves Rust out.
- `join.sh` and `dist.sh` do not build `join-zenc`; build it first (`docs/setup.md`, section 6).
- Docker gives the toolchain of the published Linux numbers: `docker build -t zenc-geo docker`, then `docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/zenc-geo" zenc-geo ./tests.sh`.

**Fuzzing on a Mac shows a few mismatches that are not bugs here** (about 7 in 1,000,000 results): GEOS's unstable `std::sort` orders equal items (mostly edges in its spatial index) differently with libc++ and libstdc++ (`tests/parity/known.md`). Linux with gcc is the reference, and must give 0. `--suite` gives 0 mismatches on both. `HOSTS="..." tests/parity/farm.sh N SEED` runs fuzzing on remote Linux machines.

## Compiler updates

`../zenc` is a clone of `zenc-lang-ce/zenc`, on the branch `local/fix-685-686` (`main` plus the correction that `docker/zenc-685-686.patch` holds). Follow its `main`, never `next/0.6`. `Zuhaitz-dev/zenc-lang` is the older compiler: do not build with it.

- To get an update or change the version, use `docs/setup.md`, section 12. Do not change the pinned commit before `tests.sh` and `run.sh --suite` pass with the new compiler.
- To check for updates: `git -C ../zenc fetch origin && git -C ../zenc log --oneline 071746b2..origin/main`, and `gh pr view N -R zenc-lang-ce/zenc --json state,mergedAt` for N = 700, 697 and 699.
- Keep the patch and the branch `local/fix-685-686` until 700, 697 and 699 are all `MERGED` and in `origin/main`, and the tests pass on `main` without the patch. `CLOSED` is not merged.
- Correct compiler problems in `../zenc`, on a branch from `main`, not here. Pull requests go to `zenc-lang-ce/zenc`, from the fork `mraad/zenc-lang`.

## Architecture

Two independent native stacks, plus the binding. Only `geos.zc` may depend on GEOS; the test `tests/test_examples.sh` builds the native examples without it.

- **Overlay stack:** `native.zc` (WKB, area, centroid, hull, point in polygon) → `overlay.zc` (intersection) → `buffer.zc`. Simple polygons without holes, interleaved x, y. The fast `orient` in `minmax.h` is not robust, so degenerate contacts return `Err`, never a wrong area. Keep that contract.
- **`relate/`:** a port of JTS RelateNG for all 2D types, also invalid, empty and non-finite. `geom.zc` holds an immutable `Geom` with flat arrays. `relate.zc` is the engine: cheap cases first (dimension, envelope, `rectangle.zc`, `locate.zc`), then `edges.zc` finds contacts as flat node records, `node.zc` evaluates each point, and `matrix.zc` raises DE-9IM cells until the predicate is decided. `batch.zc` adds threads. Predicates return 0, 1 or 2 (error). `valid.zc` (range and validity) and `repair.zc` use these modules, and no other module calls them.
- `join.zc` (threads, shards, raster filter) uses the overlay stack. `records.zc` reads the data files and times the passes for all benchmarks.
- `tests/parity/`: `oracle.zc` wraps GEOS (also used by the `bench-relate` and `bench-batch` programs), `fuzz.zc` makes the pairs, `parity.zc` runs GEOS in a separate process because some inputs crash it.

Memory pattern: a scratch object grows and is used again. Use one per thread; `Geom` and prepared geometries are read-only and can be shared.

### Rules for `relate/`

- The goal is **the same result as unprepared GEOS 3.15.1, including its wrong answers**, not a more correct one. Do not "fix" the arithmetic.
- Operation order in `robust.zc`, edge order in `index.zc` (STR tree), `sort.zc` (libstdc++ `std::sort`) and `nanset.zc` (`std::set` with NaN) copy GEOS on purpose. Do not replace them with simpler equivalents.
- No fused multiply-add: it changes signs in the orientation test. Do not use `orient` from `minmax.h` here.
- A mismatch is accepted only with a decision in `tests/parity/known.md`. Add each new mismatch as a case in `tests/parity/cases/`.
- Write from the JTS source (EDL license, `relate/LICENSE-JTS.txt`), not from the GEOS source (LGPL).

## Zen C pitfalls

`docs/zenc-notes.md` has the details.

- `std/sort.zc` cannot sort structs with the unpatched compiler (#685). Use the pattern of `sort_points` in `native.zc`.
- There are no bounds checks.
- The type of a SIMD comparison needs an explicit type and a cast: `let m: i64x2 = (i64x2)(a < b);`.
- A new C typedef from a header goes into `c_types` in `zenc.json`.

## Results and documentation

- `results-*.csv` are committed measurements; the scripts write to ignored files (`results.csv`, `target/`). `docs/summarize.py`, `docs/relate_table.py` and `docs/batch_table.py` print the tables of `docs/benchmarks.md`; `uv run docs/figures.py` draws the figures.
- `gen.zc` data differs in the last bits between macOS and glibc. For a comparison across machines, copy `polys.bin`; do not generate it again.
- The documentation uses short, simple STE-style sentences. If a module's behavior changes, update `docs/how-it-works.md`, and `examples/expected.txt` if the output changes.
