#!/usr/bin/env bash
# Distributed zonal-overlay join: one contiguous shard of the polygons per node.
#
#   ./dist.sh <n> <impl> node...      node = host:threads:data_dir, host "local" = this machine
#   ./dist.sh 1000000 native local:16:data/1000000 xeon48:48:data/mac1m e5:8:data/mac1m
#
# Every node must hold the same polys.bin; the script compares the sha256 values. The
# generator's sin/cos differ between macOS and glibc, so copy the file, do not generate it.
# Phase 1 runs every node on the same calibration shard; its speed sets the shares.
# Phase 2 runs all shards at once, then sums the areas and the relation counts.
set -euo pipefail
cd "$(dirname "$0")"
N=$1; IMPL=$2; shift 2
NODES=("$@")
CAL=${CAL:-100000}
[ "$CAL" -le "$N" ] || CAL=$N
REMOTE_DIR=${REMOTE_DIR:-zenc-geo-bench/zenc-geo}
TMP=$(mktemp -d)
# One master ssh connection per host, opened by the file check and reused, so
# that the timed run does not pay for connection setup. The sockets live in a short
# /tmp path: a socket path must be under 104 bytes, and %C alone is 40.
CTL=$(mktemp -d /tmp/zg.XXXXXX)
SSH=(ssh -o BatchMode=yes -o ControlMaster=auto -o "ControlPath=$CTL/%C" -o ControlPersist=120)
cleanup() {
	for n in "${NODES[@]}"; do [ "${n%%:*}" = local ] || "${SSH[@]}" -O exit "${n%%:*}" 2>/dev/null || true; done
	rm -rf "$TMP" "$CTL"
}
trap cleanup EXIT
now() { python3 -c 'import time; print(time.time())'; }

# run_node <i> <lo> <hi> <out>: one join shard on node i, CSV on stdout, counts on stderr.
run_node() {
	IFS=: read -r host threads dir <<<"${NODES[$1]}"
	if [ "$host" = local ]; then
		./join-zenc "$IMPL" "$dir" "$threads" 1 "$2" "$3" >"$4" 2>"$4.err"
	else
		"${SSH[@]}" "$host" "cd $REMOTE_DIR && LD_LIBRARY_PATH=\$HOME/.local/geos-3.15.1/lib ./join-zenc $IMPL $dir $threads 1 $2 $3" >"$4" 2>"$4.err"
	fi
}
ms() { cut -d, -f4 "$1"; }

# run_all <phase> <lo...> -- <hi...>: one job per node; stops if any job fails or
# prints no CSV row, so that a missing shard can never look like a smaller total.
run_all() {
	local phase=$1 pids=() i
	for i in "${!NODES[@]}"; do run_node "$i" "${LO[i]}" "${HI[i]}" "$TMP/$phase$i" & pids[i]=$!; done
	for i in "${!NODES[@]}"; do
		if ! wait "${pids[i]}" || [ "$(grep -c ',join,' "$TMP/$phase$i")" -ne 1 ]; then
			echo "dist: ${NODES[i]} failed in $phase:" >&2
			cat "$TMP/$phase$i.err" >&2
			exit 1
		fi
	done
}

SUM='{ sha256sum "$1/polys.bin" 2>/dev/null || shasum -a 256 "$1/polys.bin"; } | cut -d" " -f1'
ref=
for n in "${NODES[@]}"; do
	IFS=: read -r host _ dir <<<"$n"
	if [ "$host" = local ]; then h=$(sh -c "$SUM" sh "$dir"); else h=$("${SSH[@]}" "$host" "cd $REMOTE_DIR && sh -c '$SUM' sh $dir" </dev/null); fi
	[ -n "$h" ] || { echo "dist: $n has no readable polys.bin" >&2; exit 1; }
	[ "$h" = "${ref:=$h}" ] || { echo "dist: $n has a different polys.bin than ${NODES[0]}" >&2; exit 1; }
done

echo "calibrating on polygons 0..$CAL" >&2
LO=(); HI=()
for i in "${!NODES[@]}"; do LO[i]=0; HI[i]=$CAL; done
run_all cal
w=(); sum=0
for i in "${!NODES[@]}"; do
	w[i]=$(awk -v t="$(ms "$TMP/cal$i")" 'BEGIN { printf "%.9f", 1 / t }')
	sum=$(awk -v a="$sum" -v b="${w[i]}" 'BEGIN { printf "%.9f", a + b }')
	echo "  ${NODES[i]}: $(ms "$TMP/cal$i") ms" >&2
done

lo=0; los=(); his=()
for i in "${!NODES[@]}"; do
	if [ "$i" -eq $((${#NODES[@]} - 1)) ]; then hi=$N; else
		hi=$(awk -v lo="$lo" -v n="$N" -v w="${w[i]}" -v s="$sum" 'BEGIN { printf "%d", lo + n * w / s }')
	fi
	los[i]=$lo; his[i]=$hi; lo=$hi
done

LO=("${los[@]}"); HI=("${his[@]}")
t0=$(now)
run_all run
t1=$(now)

slowest=0; area=0
for i in "${!NODES[@]}"; do
	m=$(ms "$TMP/run$i")
	echo "  ${NODES[i]}: polygons ${los[i]}..${his[i]}, join $m ms" >&2
	slowest=$(awk -v a="$slowest" -v b="$m" 'BEGIN { print (b > a) ? b : a }')
	area=$(awk -v a="$area" -v b="$(cut -d, -f6 "$TMP/run$i")" 'BEGIN { printf "%.12e", a + b }')
done
counts=$(cat "$TMP"/run*.err | awk '{ for (i = 3; i <= NF; i++) { split($i, kv, "="); if (kv[1] != "lo" && kv[1] != "hi" && kv[1] != "tiles") c[kv[1]] += kv[2] } }
	END { for (k in c) printf "%s=%d ", k, c[k] }')
echo "counts $counts" >&2
# CSV: impl,op,n,wall_ms,slowest_node_join_ms,checksum
awk -v t0="$t0" -v t1="$t1" -v s="$slowest" -v a="$area" -v n="$N" -v k="${#NODES[@]}" -v imp="$IMPL" \
	'BEGIN { printf "zenc-%s-dist%d,join,%d,%.3f,%.3f,%s\n", imp, k, n, (t1 - t0) * 1000, s, a }'
grep -q 'failed=0 ' <<<"$counts " || { echo "dist: some pairs failed" >&2; exit 1; }
