#!/usr/bin/env bash
# The GEOS parity harness (docs/relate-design.md, section 5). It exits non-zero on any mismatch.
#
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
	--self-test | --suite) mode=$1 ;;
	--fuzz | --primitives) mode=$1; n=$2; shift ;;
	--seed) seed=$2; shift ;;
	--from) base=$2; shift ;;
	--nonfinite | --big) opts+=("$1") ;;
	--as | --show) opts+=("$1" "$2"); shift ;;
	*) echo "run.sh: unknown option $1" >&2; exit 3 ;;
	esac
	shift
done
[ -n "$mode" ] || { sed -n '2,11p' "$0"; exit 3; }

mkdir -p target
"$ZC" build tests/parity/parity.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o "$P"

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
