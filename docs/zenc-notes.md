# Zen C notes

Zen C is before version 1.0. This document gives the compiler problems that this project found, and the code that avoids them.

**Contents:** [1. The compiler repository](#1-the-compiler-repository) · [2. Open problem](#2-open-the-generic-sort-cannot-sort-a-struct-685) · [3. Corrected problems](#3-corrected-in-zenc-lang-cezenc) · [4. Other points](#4-other-points)

## 1. The compiler repository

This project started with `zc` from `Zuhaitz-dev/zenc-lang`. The development continues in [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc), and zenc-geo now needs that compiler. With the older compiler, `tests/test_batch.zc` fails, because `@thread_local` on a global has no effect there.

| Repository | Function | Use |
|---|---|---|
| [`Zuhaitz-dev/zenc-lang`](https://github.com/Zuhaitz-dev/zenc-lang) | The original compiler | Reference only. The last commit on `main` is from 2026-10-25 (`b3f550e9`) |
| [`zenc-lang-ce/zenc`](https://github.com/zenc-lang-ce/zenc) | A fork of the original. It has all commits of the original `main`, and the new work | The compiler for zenc-geo, in `../zenc` |
| [`mraad/zenc-lang`](https://github.com/mraad/zenc-lang) | A personal fork | It holds the branch of [pull request 699](https://github.com/zenc-lang-ce/zenc/pull/699). Do not delete it while 699 is open |
| [`mraad/zenc-geo`](https://github.com/mraad/zenc-geo) | This project. It is not a fork, and it has no compiler code except the patch in `docker/` | All geometry work |

To get compiler updates, use section [12 of setup.md](setup.md#12-stay-in-sync-with-the-compiler). On 2026-12-25, `main` was still at `071746b2`, and the pull requests 697, 699 and 700 were open.

A test compared the two compilers when the project changed to the new repository (commit `2b23e31a`):

| Check | Result |
|---|---|
| GEOS and JTS test files (Mac) | 197,858 equal results, 0 mismatches |
| 11,000,000 random pairs (xeon96) | 0 mismatches |
| 1,000,000 random pairs (Mac) | 294 mismatches, the same with the two compilers. They come from GEOS on the Mac ([`known.md`](../tests/parity/known.md)) |
| Time, new compiler / older compiler, 59 operations (xeon96) | 0.985 to 1.029, median 1.00. All checksums are equal |

After this test, the project measured the tables of [`benchmarks.md`](benchmarks.md) again with the new compiler, at commit `071746b2`. Two older results come from the older compiler: the table of corrections in section [5.11 of benchmarks.md](benchmarks.md#511-corrections-after-the-measurements), and the kernel test in section [5.12 of benchmarks.md](benchmarks.md#512-spatial-predicates-the-algorithm-makes-the-difference-not-the-language).

## 2. Open: the generic sort cannot sort a struct ([#685](https://github.com/zenc-lang-ce/zenc/issues/685))

- `std/sort.zc` compares elements with `<` and `>`. Zen C lets a struct define `lt` and `gt`, and in normal code `a < b` then calls `lt`. In `sort`, the generated C compares two structs, and the C compiler stops with "invalid operands to binary expression".
- Workaround: `native.zc` has `sort_points`, a copy of the std quicksort that calls `point_lt`.
- Program: [`docs/zc-findings/generic_sort_ignores_lt.zc`](zc-findings/generic_sort_ignores_lt.zc).
- With the correction, a struct must define `lt` and also `gt`. With `lt` only, `sort` still does not compile.
- Status on 2026-12-23: [pull request 699](https://github.com/zenc-lang-ce/zenc/pull/699) corrects this problem, and [pull request 697](https://github.com/zenc-lang-ce/zenc/pull/697) corrects [#686](https://github.com/zenc-lang-ce/zenc/issues/686). 697 contains [pull request 700](https://github.com/zenc-lang-ce/zenc/pull/700), which must be merged first. They are not merged. `docker/zenc-685-686.patch` has a correction for the two problems.
- Keep the patch until the three pull requests are merged. An earlier version of 697 stopped some generic calls, for example `same(word[1])` for a string `word` ([report](https://github.com/zenc-lang-ce/zenc/pull/697#issuecomment-7995296597)). The version `9270290c` corrects this.
- A test on 2026-12-24 compared the patch with the pull requests (697 at `9270290c` and 699 at `168b867c`, on `071746b2`), on two Macs and three Linux machines. It found no regression:
  - `zc` writes equivalent C code for zenc-geo: only the declared type of three locals is different (`int32_t` or `double`, not `ZC_AUTO`).
  - `tests.sh` and `make test` of the compiler pass, and the parity suite has 0 mismatches, on all five machines.
  - Random pairs on Linux: 0 mismatches in 10,000,000 (x86-64, gcc 13.3), 2,000,000 (arm64, gcc 13.3) and 1,000,000 (x86-64, gcc 11.4). The runs with `--nonfinite` and `--big` also have 0.
  - Random pairs on the Mac: 277 mismatches in 1,000,000, the same number as with the patch. They come from GEOS on the Mac ([`known.md`](../tests/parity/known.md)).
- If the pull requests change before they are merged, do this test again. It did not use gcc 16.2, and it did not measure time.

## 3. Corrected in `zenc-lang-ce/zenc`

The links go to the reports in the older repository, which have a small program for each problem.

| Problem in the older compiler | Report |
|---|---|
| A local without a type, set from a C function, could get the type of a variable in a different function. **This could give a wrong result without a message.** | [#555](https://github.com/Zuhaitz-dev/zenc-lang/issues/555) |
| A local dropped `const` from the type of its value. | [#556](https://github.com/Zuhaitz-dev/zenc-lang/issues/556) |
| An `include` in an imported file was not found, if the output was in a different directory. | [#557](https://github.com/Zuhaitz-dev/zenc-lang/issues/557) |
| `ZC_ROOT` did not set the location of the standard library, but the documentation said so. | [#558](https://github.com/Zuhaitz-dev/zenc-lang/issues/558) |
| `@thread_local` on a global had no effect, and all threads shared the variable. **This could give a wrong result without a message.** The thread sanitizer found it in `relate/`. | [#559](https://github.com/Zuhaitz-dev/zenc-lang/issues/559) |
| `(i64)-1` became `i64 - 1`, and the C compiler stopped. | Not reported |

## 4. Other points

- `zc` does not know C typedefs from a header, for example `GEOSGeometry`. It warns for each use. A `zenc.json` file with a `c_types` list stops the warnings (section [3 of how-it-works.md](how-it-works.md#3-how-the-binding-works)).
- The type of a comparison of two SIMD vectors is `bool` for `zc`. Give the local a type and use a cast: `let m: i64x2 = (i64x2)(a < b);`.
- `zc` warns if a function gets a pointer to a local array and its result goes into a global, also if the result does not point into the array. `bench.zc` has its path on the heap for this reason. From version 0.6, these warnings will be errors.
- Zen C's `Time::now` gives milliseconds only. `bench.zc` uses `clock_gettime` from C directly.
