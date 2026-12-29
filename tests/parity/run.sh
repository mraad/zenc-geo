#!/usr/bin/env bash
# The checks of relate/ (docs/how-it-works.md, section 8). `--exact` decides if an answer is right. The other modes compare with GEOS,
# which has wrong answers (known.md), so a mismatch there needs a look. Each mode exits non-zero on any mismatch.
#
#   run.sh --exact N [--seed S] [--from I] [--big]
#                                   random pairs against exact arithmetic: no answer may differ
#   run.sh --exact-suite            GEOS and JTS test files, and cases/*.txt, against exact arithmetic
#   run.sh --self-test              checks the harness: GEOS against GEOS, and planted errors
#   run.sh --suite                  GEOS and JTS test files, and cases/*.txt
#   run.sh --primitives N [--seed S] [--from I]
#                                   orientation, segments and rings, compared bit for bit
#   run.sh --fuzz N [--seed S] [--from I]
#                                   random pairs from case I on, split over the processors
#
# Other options (--as, --show, --nonfinite, --big) go to the parity program.
set -euo pipefail
cd "$(dirname "$0")/../.."
ZC=${ZC:-../zenc/zc}
GEOS_SHA=355bdf141fbe22ba87d80c8324fc23213bfe7bcd   # tag 3.15.1
JTS_SHA=2bedbab61d007fbeb0d61696fdc8cf50bf05edeb
P=target/parity

mode=""; n=0; seed=1; base=0; opts=()
while [ $# -gt 0 ]; do
	case $1 in
	--self-test | --suite | --exact-suite) mode=$1 ;;
	--fuzz | --primitives | --exact) mode=$1; n=$2; shift ;;
	--seed) seed=$2; shift ;;
	--from) base=$2; shift ;;
	--nonfinite | --big) opts+=("$1") ;;
	--as | --show) opts+=("$1" "$2"); shift ;;
	*) echo "run.sh: unknown option $1" >&2; exit 3 ;;
	esac
	shift
done
[ -n "$mode" ] || { sed -n '2,16p' "$0"; exit 3; }

# The test files keep their own licenses, so they are downloaded and not committed.
suite() {
	local out=target/suite.txt
	[ -s "$out" ] && return
	mkdir -p data/suite
	local src
	for src in "libgeos/geos $GEOS_SHA" "locationtech/jts $JTS_SHA"; do
		set -- $src
		local dir="data/suite/${1#*/}-$2"
		[ -d "$dir" ] && continue
		rm -rf "$dir.tmp" && mkdir "$dir.tmp"
		curl -fsSL "https://github.com/$1/archive/$2.tar.gz" | tar xz -C "$dir.tmp" --strip-components 1
		mv "$dir.tmp" "$dir"
	done
	python3 -I tests/parity/xml2cases.py data/suite/geos-$GEOS_SHA data/suite/jts-$JTS_SHA > "$out.tmp"
	mv "$out.tmp" "$out"
}

mkdir -p target
if [[ "$mode" = --exact* ]]; then
	export mode JUDGE=${BLOOD:-../blood-geo}/parity/exact.py D=target/exact.d JOBS=1 MAX_EDGES=400 seed base n
	big=""; [[ " ${opts[*]-} " != *" --big "* ]] || big=big
	export big block=1000; [ -z "$big" ] || block=50
	rm -rf "$D" && mkdir "$D"
	"$ZC" build tests/parity/exact.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o "$D/run"
	# The judge gives 2 for a shape that it leaves out.
	export same='import sys
x, y = (memoryview(open(f, "rb").read()).cast("I") for f in sys.argv[1:])
bad = [i for i in range(max(len(x), len(y))) if x[i] != 2 and x[i] != y[i]]
sys.exit(f"validity: wrong for shapes {bad[:9]}" if bad else 0)'
	python3 -I tests/parity/signs.py "$D/run" 20000 "$seed"
	# The judge itself has to find changed answers.
	printf '#!/bin/sh\n"%s" "$@" | LC_ALL=C tr "\\000\\001" "\\001\\000"\n' "$PWD/$D/run" > "$D/planted"
	chmod +x "$D/planted"
	"$D/run" gen 100 "$seed" 0 > "$D/planted.cases"
	python3 -I "$JUDGE" judge "$D/planted.cases" "$D/planted" > "$D/planted.out" 2>&1 || true
	grep -q ': wrong in [1-9]' "$D/planted.out" || { echo "exact: planted errors were not found"; exit 1; }
	python3 -I "$JUDGE" valid "$D/planted.cases" > "$D/planted.v1"
	"$D/planted" valid < "$D/planted.cases" > "$D/planted.v2"
	! python3 -I -c "$same" "$D/planted.v1" "$D/planted.v2" 2> /dev/null || { echo "exact: planted validity errors were not found"; exit 1; }
	one() {
		local f=$D/$1 left=$((n - $1 * block))
		[ "$left" -lt "$block" ] || left=$block
		if [ "$mode" = --exact ]; then "$D/run" gen "$left" "$seed" $((base + $1 * block)) $big > "$f.cases"
		else "$D/run" read "$1" "$n" < target/cases.txt > "$f.cases"; fi &&
			python3 -I "$JUDGE" judge "$f.cases" "$D/run" > "$f.log" 2>&1 &&
			python3 -I "$JUDGE" valid "$f.cases" > "$f.v1" && "$D/run" valid < "$f.cases" > "$f.v2" &&
			python3 -I -c "$same" "$f.v1" "$f.v2" >> "$f.log" 2>&1 && ! grep -q ': wrong in [1-9]' "$f.log" ||
			{ echo "FAILED: $f.cases" | tee -a "$f.log"; return 0; }
		rm "$f.cases" "$f.v1" "$f.v2"
	}
	export -f one
	last=$(((n - 1) / block))
	if [ "$mode" = --exact-suite ]; then
		suite
		cat target/suite.txt tests/parity/cases/*.txt > target/cases.txt
		export n=100
		last=99
	fi
	seq 0 $last | xargs -P "$(getconf _NPROCESSORS_ONLN)" -I{} bash -c 'one {}'
	awk '/ pairs judged/ { s += $1 } END { print s, "valid pairs judged" }' "$D"/*.log
	! grep -q FAILED "$D"/*.log || { cat "$D"/*.log | grep -A3 'wrong in [1-9]\|wrong for' | cut -c1-600 | head -40 || true; echo "exact: FAILED"; exit 1; }
	echo "exact: ok"
	exit
fi
"$ZC" build tests/parity/parity.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o "$P"

# fuzz <total> <seed> [options]: blocks of cases, one process each; prints the added counts.
fuzz() {
	local total=$1 s=$2 jobs block rc=0 mode_flag=--fuzz
	[ "$mode" != --primitives ] || mode_flag=--primitives
	shift 2
	jobs=$(getconf _NPROCESSORS_ONLN)
	block=$((total / (jobs * 8) + 1))
	local logs; logs=$(mktemp -d target/fuzz.XXXXXX)
	seq 0 $(((total - 1) / block)) | xargs -P "$jobs" -I{} sh -c '
		from=$(($1 * $2)); left=$(($3 - from))
		[ "$left" -lt "$2" ] || left=$2
		i=$1; logs=$4; bin=$5; seed=$6; base=$7; kind=$8; shift 8
		"$bin" "$kind" "$left" --seed "$seed" --from "$((base + from))" "$@" > "$logs/$(printf %06d "$i")"' \
		sh {} "$block" "$total" "$logs" "$P" "$s" "$base" "$mode_flag" "$@" || rc=1
	# Only the mismatches. The summary counts the rest.
	cat "$logs"/* | awk '/^[^ ]/{p=/^MISMATCH/} p' | head -400 || true
	cat "$logs"/* | awk '/^cases /{for(i=1;i<NF;i+=2) if($i!="hash"){if(!($i in v))k[++m]=$i; v[$i]+=$(i+1)} else h=h $(i+1)}
		END{for(i=1;i<=m;i++) printf "%s %d  ",k[i],v[k[i]]; print ""; print h > "'"$logs"'/hash"}'
	cp "$logs/hash" target/fuzz.hash
	rm -rf "$logs"
	return $rc
}

fail() { echo "self-test: FAILED: $1" >&2; exit 1; }

case $mode in
--suite)
	suite
	cat target/suite.txt tests/parity/cases/*.txt > target/cases.txt
	"$P" ${opts[@]+"${opts[@]}"} target/cases.txt
	;;
--fuzz | --primitives)
	fuzz "$n" "$seed" ${opts[@]+"${opts[@]}"}
	;;
--self-test)
	suite
	cat target/suite.txt tests/parity/cases/*.txt > target/cases.txt
	echo "GEOS against GEOS, suite:"
	"$P" --as geos --show 0 target/cases.txt > target/self.log || fail "GEOS does not match itself on the suite"
	tail -1 target/self.log
	grep -q '^CRASH in GEOS' target/self.log || fail "the crash of GEOS issue 1594 is not recorded"
	echo "GEOS against GEOS, fuzzing:"
	fuzz 200000 1 --as geos --show 0 || fail "GEOS does not match itself on random pairs"
	cp target/fuzz.hash target/fuzz.hash1
	fuzz 200000 1 --as geos --show 0 > /dev/null
	cmp target/fuzz.hash target/fuzz.hash1 || fail "the same seed gives other cases"
	fuzz 200000 2 --as geos --show 0 > /dev/null
	! cmp -s target/fuzz.hash target/fuzz.hash1 || fail "another seed gives the same cases"
	echo "GEOS against GEOS, NaN and infinity:"
	fuzz 200000 1 --as geos --nonfinite --show 0 || fail "GEOS does not match itself on NaN and infinity"
	echo "Planted errors:"
	! "$P" --as planted --fuzz 2000 --seed 1 > target/planted.log || fail "the planted errors are not found"
	grep -q '^    within.*: GEOS false, ours true' target/planted.log || fail "the wrong predicate is not found"
	grep -q 'crosses.*: GEOS .*, ours CRASH' target/planted.log || fail "the planted crash is not found"
	grep -q '^    smaller: within' target/planted.log || fail "a mismatch is not made smaller"
	tail -1 target/planted.log
	echo "self-test: OK"
	;;
esac
