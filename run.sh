#!/usr/bin/env bash
# Usage: ./run.sh [rounds] [reps] [n_polygons...]   (defaults: 3 10 10000 100000)
# Builds zenc-geos and zenc-native, and rust-geo and rust-geos (from hare-geo, read only),
# generates data, runs every round, writes results.csv and exits non-zero if any checksum
# disagrees with GEOS. Without cargo or hare-geo, it leaves out the two Rust programs.
# IMPLS selects the programs, for example IMPLS="zenc-geos zenc-native".
set -euo pipefail
cd "$(dirname "$0")"
ROUNDS=${1:-3}; REPS=${2:-10}; shift $(( $# > 2 ? 2 : $# )) || true
SIZES=("${@:-10000 100000}"); SIZES=(${SIZES[@]})
POINTS=1000000
ZC=${ZC:-../zenc/zc}
HARE_GEO=${HARE_GEO:-../hare-geo}

if [ -z "${IMPLS:-}" ]; then
	IMPLS="zenc-geos zenc-native"
	if command -v cargo >/dev/null && [ -f "$HARE_GEO/rust/Cargo.toml" ]; then IMPLS="rust-geo rust-geos $IMPLS"
	else echo "run.sh: no cargo or no $HARE_GEO: the Rust programs are left out" >&2; fi
fi
for i in $IMPLS; do
	case $i in rust-geo | rust-geos | zenc-geos | zenc-native) ;; *) echo "run.sh: unknown program $i" >&2; exit 2 ;; esac
done
# GEOS is the checksum reference, from rust-geos (hare-geo's rule) or else from zenc-geos.
case $IMPLS in
*rust-geos*) ref=rust-geos ;;
*zenc-geos*) ref=zenc-geos ;;
*) echo "run.sh: IMPLS needs zenc-geos or rust-geos, the checksum reference" >&2; exit 2 ;;
esac
mkdir -p target
# hare-geo's Rust benchmark, built here so hare-geo is not written to.
case $IMPLS in *rust-*) cargo build --release -q --manifest-path "$HARE_GEO/rust/Cargo.toml" --target-dir target ;; esac
"$ZC" build gen.zc --release -q -o target/gen
# Run from this directory: zc reads ./zenc.json (the GEOS C types).
"$ZC" build bench.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o bench-zenc

echo "round,impl,op,n,median_ms,min_ms,checksum" > results.csv
for n in "${SIZES[@]}"; do
	mkdir -p "data/$n"
	[ -s "data/$n/polys.bin" ] || target/gen "$n" "$POINTS" "data/$n"
	for r in $(seq "$ROUNDS"); do
		for i in $IMPLS; do
			case $i in
			rust-*) cmd="target/release/bench ${i#rust-}" ;;
			zenc-*) cmd="./bench-zenc ${i#zenc-}" ;;
			esac
			echo ">> n=$n round=$r $cmd" >&2
			$cmd "data/$n" "$REPS" | sed "s/^/$r,/" >> results.csv
		done
	done
done

# Checksums. Buffer from geo uses a different arc approximation than GEOS, so it gets a looser
# tolerance.
awk -F, -v geos="$ref" 'NR > 1 && $2 == geos { ref[$3 "," $4] = $7 }
NR > 1 { rows[NR] = $0 }
END {
	bad = 0
	for (i in rows) {
		split(rows[i], f, ",")
		if (!((f[3] "," f[4]) in ref)) { printf "NO REFERENCE for %s\n", rows[i]; bad = 1; continue }
		r = ref[f[3] "," f[4]]
		tol = (f[3] == "intersection") ? 1e-6 : (f[3] == "buffer") ? ((f[2] == "rust-geo") ? 1e-3 : 1e-9) : 1e-9
		d = (r == 0) ? f[7] - r : (f[7] - r) / r
		if (d < 0) d = -d
		if (d > tol || d != d) { printf "CHECKSUM MISMATCH %s vs ref %s (rel %.2e)\n", rows[i], r, d; bad = 1 }
	}
	exit bad
}' results.csv && echo "all checksums agree" >&2
