#!/usr/bin/env bash
# Compares validity and repair with GEOS 3.15.1 on random pairs. It exits non-zero on any mismatch.
#
#   repair.sh [N] [SEED]      N pairs (default 60000): plain, with NaN and infinity, and big ones, a third each
#
# The judge of the repairs is ../blood-geo/parity/repair.c (read only: never write there).
set -euo pipefail
cd "$(dirname "$0")/../.."
ZC=${ZC:-../zenc/zc}
export SEED=${2:-1} T=target/repair BLOCK=1000
n=${1:-60000}
[ "$(geos-config --version)" = 3.15.1 ]
rm -rf $T && mkdir -p $T
"$ZC" build tests/parity/repair.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o $T/ours
cc -O2 $(geos-config --cflags) "${BLOOD:-../blood-geo}/parity/repair.c" -o $T/judge $(geos-config --clibs) -lm

block() {
	local f=$T/$1.$2
	{ $T/ours $BLOCK "$SEED" $(($2 * BLOCK)) "$1" "$f.cases" "$f.answers" && $T/judge "$f.cases" "$f.answers"; } > "$f.log" 2>&1 || echo "FAILED $1 $2" >> "$f.log"
	rm -f "$f.cases" "$f.answers"
}
export -f block
for k in plain nonfinite big; do for i in $(seq 0 $((n / 3 / BLOCK - 1))); do echo "$k $i"; done; done |
	xargs -P "$(getconf _NPROCESSORS_ONLN)" -L 1 bash -c 'block "$1" "$2"' block
cat $T/*.log | grep -vE '^(valid|repair) ' | cut -c1-600 | head -40 || true
awk '/^valid /{ s += $2; b += $4; x += $6 } END { print "validity:", s, "equal results,", b, "mismatches,", x, "other results for extreme coordinates" }' $T/*.log
# "repair 4000 shapes: 3188 valid, 561 repaired, .., widest difference 7.1e-13"
awk '/^repair [0-9]/{ m = split($0, p, /[:,] /); for (i = 2; i < m; i++) { c = p[i]; sub(/ .*/, "", c); w = p[i]; sub(/^[0-9]+ /, "", w); if (!(w in t)) name[++k] = w; t[w] += c } }
	END { printf "repair:"; for (i = 1; i <= k; i++) printf " %d %s%s", t[name[i]], name[i], (i < k ? "," : "\n") }' $T/*.log
! grep -q '^FAILED' $T/*.log && [ "$(cat $T/*.log | grep -c '^repair [0-9]')" = $((n / 3 / BLOCK * 3)) ] && echo "repair: ok" || { echo "repair: FAILED"; exit 1; }
