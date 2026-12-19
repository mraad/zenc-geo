#!/usr/bin/env bash
# Join benchmark on this machine: ./join.sh <machine_name> <threads> [reps]
# Needs data/100000 and data/1000000 (polys.bin). Prints machine,impl,op,n,median_ms,min_ms,checksum;
# the relation counts go to stderr.
# Exits 1 if two methods disagree on the checksum (total area) for the same n.
set -euo pipefail
cd "$(dirname "$0")"
M=$1; T=$2; R=${3:-3}
OUT=$(mktemp); trap 'rm -f "$OUT"' EXIT
run() { ./join-zenc "$@" | sed "s/^/$M,/" | tee -a "$OUT"; }
for i in geos native raster; do run "$i" data/100000 1 "$R"; done
for i in native raster; do run "$i" data/100000 "$T" "$R"; done
run native data/1000000 1 "$R"
for i in native raster; do run "$i" data/1000000 "$T" "$R"; done
awk -F, '{ if (!($4 in ref)) ref[$4] = $7; d = ($7 - ref[$4]) / ref[$4]; if (d < 0) d = -d
	if (d > 1e-9) { printf "CHECKSUM MISMATCH %s vs %s\n", $0, ref[$4] > "/dev/stderr"; bad = 1 } }
	END { exit bad }' "$OUT"
