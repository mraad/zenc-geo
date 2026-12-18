#!/usr/bin/env bash
# Usage: ./run.sh [rounds] [reps] [n_polygons...]   (defaults: 3 10 10000 100000)
# Builds rust-geo, rust-geos (from hare-geo, read only), zenc-geos and
# zenc-native, generates data, runs every round, writes results.csv and exits
# non-zero if any checksum disagrees with rust-geos.
set -euo pipefail
cd "$(dirname "$0")"
ROUNDS=${1:-3}; REPS=${2:-10}; shift $(( $# > 2 ? 2 : $# )) || true
SIZES=("${@:-10000 100000}"); SIZES=(${SIZES[@]})
POINTS=1000000
ZC=${ZC:-../zenc-lang/zc}
HARE_GEO=${HARE_GEO:-../hare-geo}

# hare-geo's data generator and Rust benchmark, built here so hare-geo is not written to.
cargo build --release -q --manifest-path "$HARE_GEO/rust/Cargo.toml" --target-dir target
RB=target/release
# Run from this directory: zc reads ./zenc.json (the GEOS C types).
"$ZC" build bench.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o bench-zenc

echo "round,impl,op,n,median_ms,min_ms,checksum" > results.csv
for n in "${SIZES[@]}"; do
	mkdir -p "data/$n"
	[ -s "data/$n/polys.bin" ] || "$RB/gen" "$n" "$POINTS" "data/$n"
	for r in $(seq "$ROUNDS"); do
		for cmd in "$RB/bench geo" "$RB/bench geos" "./bench-zenc geos" "./bench-zenc native"; do
			echo ">> n=$n round=$r $cmd" >&2
			$cmd "data/$n" "$REPS" | sed "s/^/$r,/" >> results.csv
		done
	done
done

# Checksums: rust-geos is the reference (hare-geo's rule). Buffer from geo uses
# a different arc approximation than GEOS, so it gets a looser tolerance.
awk -F, 'NR > 1 && $2 == "rust-geos" { ref[$3 "," $4] = $7 }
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
