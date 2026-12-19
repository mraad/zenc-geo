#!/usr/bin/env bash
# Builds kernel.{zc,cpp,rs} and runs them in turns. Prints CSV: round,language,compiler,ms,checksum.
#   CCS="gcc clang-18" kernel.sh [rounds]
set -euo pipefail
cd "$(dirname "$0")"
ZC=${ZC:-../../../zenc-lang/zc}
out=../../target/kernel; mkdir -p "$out"
"$ZC" transpile kernel.zc -o "$out/zenc.c" > /dev/null
progs=()
for cc in ${CCS:-cc}; do
	"$cc" -std=gnu2x -w -O3 "$out/zenc.c" -o "$out/zenc:$cc" -lm 2> /dev/null || "$cc" -std=gnu11 -w -O3 "$out/zenc.c" -o "$out/zenc:$cc" -lm
	"$cc" -x c++ -O3 kernel.cpp -o "$out/c++:$cc" -lm
	progs+=("zenc:$cc" "c++:$cc")
done
rustc -C opt-level=3 kernel.rs -o "$out/rust:rustc"
rustc -C opt-level=3 --cfg unchecked kernel.rs -o "$out/rust:unchecked"
progs+=(rust:rustc rust:unchecked)
echo "round,language,compiler,ms,checksum"
for r in $(seq "${1:-5}"); do
	for p in "${progs[@]}"; do echo "$r,${p%%:*},${p#*:},$("$out/$p")"; done
done
