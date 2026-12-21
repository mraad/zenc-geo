#!/usr/bin/env bash
# Splits one fuzz run over remote Linux machines. Each machine gets its own range of cases,
# in proportion to its processors, so no case runs twice.
#
#   HOSTS="host1 host2" farm.sh N SEED [options of run.sh]
#   HOSTS="host1 host2" MODE=--primitives farm.sh N SEED
#
# HOSTS lists the machines (ssh names). Each needs ~/zenc-geo-bench/zenc with a built
# zc, and GEOS 3.15.1 in ~/.local/geos-3.15.1. The tree is copied to ~/zenc-geo-bench/zenc-relate.
set -euo pipefail
cd "$(dirname "$0")/../.."
HOSTS=${HOSTS:?give the ssh names of the machines, for example HOSTS="host1 host2"}
[ $# -ge 2 ] || { sed -n '2,10p' "$0"; exit 3; }
n=$1 seed=$2
shift 2
mkdir -p target/farm
rm -f target/farm/*.log

read -ra hosts <<< "$HOSTS"
cores=() total=0
for h in "${hosts[@]}"; do
	c=$(ssh -o ConnectTimeout=10 "$h" nproc)
	cores+=("$c")
	total=$((total + c))
done

from=0 sum=0 pids=()
for i in "${!hosts[@]}"; do
	h=${hosts[$i]}
	sum=$((sum + cores[i]))
	to=$((n * sum / total))
	echo "$h: cases $from to $((to - 1))"
	(
		rsync -az --exclude .git --exclude target --exclude data ./ "$h:zenc-geo-bench/zenc-relate/"
		ssh "$h" "G=\$HOME/.local/geos-3.15.1; export PATH=\$G/bin:\$PATH LD_LIBRARY_PATH=\$G/lib ZC=\$HOME/zenc-geo-bench/zenc/zc
			cd ~/zenc-geo-bench/zenc-relate && tests/parity/run.sh ${MODE:---fuzz} $((to - from)) --from $from --seed $seed $*"
	) > "target/farm/$h.log" 2>&1 &
	pids+=($!)
	from=$to
done

rc=0
for i in "${!pids[@]}"; do
	wait "${pids[$i]}" || { rc=1; echo "${hosts[$i]}: FAILED"; }
	grep -hE -A12 '^(MISMATCH|HANG)' "target/farm/${hosts[$i]}.log" | head -60 || true
	echo "${hosts[$i]}: $(tail -1 "target/farm/${hosts[$i]}.log")"
done
exit $rc
