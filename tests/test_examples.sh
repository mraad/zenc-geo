#!/usr/bin/env bash
# Builds and runs each program in examples/, and compares the output with examples/expected.txt.
# Called by tests.sh. After a planned change: UPDATE=1 tests/test_examples.sh, then examine the diff.
set -euo pipefail
cd "$(dirname "$0")/.."
ZC=${ZC:-../zenc/zc}
mkdir -p target/examples
out=target/examples/output.txt
: > "$out"
for f in examples/*.zc; do
	p=target/examples/$(basename "$f" .zc)
	# Only geos_wkt.zc needs GEOS: the others must build without it.
	flags=
	[ "$f" != examples/geos_wkt.zc ] || flags="$(geos-config --cflags) $(geos-config --clibs)"
	"$ZC" build "$f" --release -q $flags -o "$p"
	echo "== $f" >> "$out"
	"$p" >> "$out" || { echo "FAIL: $f"; exit 1; }
done
# The point in polygon program, on its small sample. It exits with 1 if GEOS does not agree.
f=examples/pip/pip.zc p=target/examples/pip
"$ZC" build "$f" --release -q $(geos-config --cflags) $(geos-config --clibs) -o "$p"
echo "== $f" >> "$out"
"$p" examples/pip/sample "$p.csv" >> "$out" 2> "$p.err" || { cat "$p.err" "$out"; echo "FAIL: $f"; exit 1; }
cat "$p.csv" >> "$out"
[ -z "${UPDATE:-}" ] || cp "$out" examples/expected.txt
diff examples/expected.txt "$out" || { echo "FAIL: the output of the examples changed"; exit 1; }
echo "examples: $(grep -c '^== ' "$out") programs give the expected output"
