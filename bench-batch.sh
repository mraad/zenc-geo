#!/usr/bin/env bash
# Benchmark of batch calls: ours, GEOS and Rust `geo` with the same number of threads, on the same pairs.
#
#   bench-batch.sh [rounds] [passes] [threads...]     default: 3 5 and 1 2 4 8 ... all processors
#
# Prints CSV, also to target/bench-batch.csv. Fails if a checksum is different.
# IMPLS="zenc geos" leaves out Rust. Without cargo, Rust is always left out.
set -euo pipefail
cd "$(dirname "$0")"
rounds=${1:-3}; passes=${2:-5}; shift $(($# < 2 ? $# : 2))
if [ $# = 0 ]; then
	all=$(getconf _NPROCESSORS_ONLN)
	for ((t = 1; t < all; t *= 2)); do set -- "$@" "$t"; done
	set -- "$@" "$all"
fi
ZC=${ZC:-../zenc/zc}
if [ -z "${IMPLS:-}" ]; then
	IMPLS="zenc geos"
	if command -v cargo >/dev/null; then IMPLS="$IMPLS geo"; else echo "$0: no cargo: Rust geo is left out" >&2; fi
fi
mkdir -p target data/relate
# shellcheck disable=SC2046
for p in bench-relate bench-batch; do
	"$ZC" build $p.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o target/$p >&2
done
case $IMPLS in *geo\ *|*geo) cargo build --release -q --manifest-path bench-relate/Cargo.toml --target-dir target ;; esac
out=target/bench-batch.csv
echo "round,impl,op,vertices,pairs,threads,median_ms,min_ms,checksum" | tee "$out"
for r in $(seq "$rounds"); do
	for size in 10:400000 100:100000 1000:4000 10000:200; do
		v=${size%:*} f=data/relate/${size%:*}.bin
		[ -s "$f" ] || target/bench-relate gen "$v" "$f"
		target/bench-batch "$f" "${size#*:}" "$passes" "$@" | sed "s/^/$r,/" | tee -a "$out"
		case $IMPLS in *geo\ *|*geo)
			target/release/bench-relate-rs batch "$f" "${size#*:}" "$passes" "$@" | sed "s/^/$r,/" | tee -a "$out" ;;
		esac
	done
done
awk -F, 'NR > 1 { k = $3 FS $4; if (!(k in ref)) ref[k] = $9; if ($9 != ref[k]) { print "different result: " $0 > "/dev/stderr"; bad = 1 } }
END { exit bad }' "$out"
