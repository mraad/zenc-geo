#!/usr/bin/env bash
# Benchmark of the spatial predicates: Zen C, GEOS (C++) and the Rust crate geo, on the same
# data. The programs take turns. Prints CSV: round,impl,workload,op,vertices,calls,
# median_ms,min_ms,checksum. Exit status 1 if zenc and geos give different checksums.
#
#   bench-relate.sh [rounds] [passes] [vertices...]     (3 10 10 100 1000 10000)
#
# IMPLS selects the programs. Without cargo, the default leaves out Rust. The Rust crate can have other results: they go to standard error.
set -euo pipefail
cd "$(dirname "$0")"
rounds=${1:-3} passes=${2:-10}
shift $(($# > 2 ? 2 : $#))
[ $# -gt 0 ] || set -- 10 100 1000 10000
ZC=${ZC:-../zenc/zc}
if [ -z "${IMPLS:-}" ]; then
	IMPLS="zenc geos"
	if command -v cargo >/dev/null; then IMPLS="$IMPLS geo"; else echo "$0: no cargo: Rust geo is left out" >&2; fi
fi
mkdir -p target data/relate
# shellcheck disable=SC2046
"$ZC" build bench-relate.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o target/bench-relate >&2
case $IMPLS in *geo\ *|*geo) cargo build --release -q --manifest-path bench-relate/Cargo.toml --target-dir target ;; esac
out=target/bench-relate.csv
echo "round,impl,workload,op,vertices,calls,median_ms,min_ms,checksum" | tee "$out"
for v in "$@"; do
	f=data/relate/$v.bin
	[ -s "$f" ] || target/bench-relate gen "$v" "$f"
	for r in $(seq "$rounds"); do
		for i in $IMPLS; do
			if [ "$i" = geo ]; then run=(target/release/bench-relate-rs)
			else run=(target/bench-relate "$i"); fi
			# GNU time gives the peak memory.
			[ ! -x /usr/bin/time ] || [ "$(uname)" != Linux ] || run=(/usr/bin/time -f "memory,$r,$i,$v,%M KB" "${run[@]}")
			"${run[@]}" "$f" "$passes" | sed "s/^/$r,/" | tee -a "$out"
		done
	done
done
awk -F, '$2 == "geos" { ref[$3 FS $4 FS $5] = $9 }
NR > 1 { sum[$2 FS $3 FS $4 FS $5] = $9 }
END {
	for (k in sum) {
		split(k, f, FS)
		r = ref[f[2] FS f[3] FS f[4]]
		if (r == "" || sum[k] == r) continue
		print "different result: " k " " sum[k] ", GEOS " r > "/dev/stderr"
		if (f[1] == "zenc") bad = 1
	}
	exit bad
}' "$out"
