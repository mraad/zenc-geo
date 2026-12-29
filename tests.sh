#!/usr/bin/env bash
# Runs the zc test files, the examples and the join test, with --release as in the benchmark.
# Each exits non-zero if a test fails.
set -euo pipefail
cd "$(dirname "$0")"
ZC=${ZC:-../zenc/zc}
mkdir -p target
for t in tests/probe.zc tests/test_*.zc; do
	"$ZC" run "$t" --release -q -o "target/$(basename "$t" .zc)" -I. $(geos-config --cflags) $(geos-config --clibs)
done
# The benchmarks must build: Zen C has one space for all names, so a new name in relate/ can clash with theirs.
for b in bench*.zc; do
	"$ZC" build "$b" --release -q -o "target/check-${b%.zc}" -I. $(geos-config --cflags) $(geos-config --clibs)
done
tests/test_examples.sh
tests/test_join.sh
