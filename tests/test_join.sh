#!/usr/bin/env bash
# Runs join.zc on 2,000 small polygons: geos, native and raster must give the same area and
# relation counts, and a polygon outside the tiles must be an error. Called by tests.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
ZC=${ZC:-../zenc-lang/zc}
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p target "$D/ok" "$D/off"
"$ZC" build join.zc --release -q $(geos-config --cflags) $(geos-config --clibs) -o target/test_join
# Star polygons where hare-geo's generator puts them: column i % 1000, row i / 1000, 3 apart.
python3 - "$D" <<'PY'
import math, random, struct, sys
random.seed(1)
def write(path, centers):
    with open(path, "wb") as f:
        for cx, cy in centers:
            a = sorted(random.random() * math.tau for _ in range(64))
            r = [(cx + q * math.cos(t), cy + q * math.sin(t)) for t in a for q in [0.5 + 0.5 * random.random()]]
            b = struct.pack("<BIII", 1, 3, 1, 65) + b"".join(struct.pack("<2d", *p) for p in r + r[:1])
            f.write(struct.pack("<I", len(b)) + b)
write(sys.argv[1] + "/ok/polys.bin", [(i % 1000, i // 1000 * 3.0) for i in range(2000)])
write(sys.argv[1] + "/off/polys.bin", [(0.0, 0.0), (5000.0, 0.0)])
PY
ref=
for a in "geos 1" "native 1" "native 3" "raster 1" "raster 3"; do
	set -- $a
	target/test_join "$1" "$D/ok" "$2" 1 >"$D/csv" 2>"$D/err" || { cat "$D/err" >&2; echo "FAIL: join $a"; exit 1; }
	got="$(awk -F, '{ printf "%.9e", $6 }' "$D/csv")$(grep -oE ' (disjoint|touches|within|overlaps)=[0-9]+' "$D/err" | tr -d '\n')"
	[ "$got" = "${ref:=$got}" ] || { echo "FAIL: join $a gives $got, geos gives $ref"; exit 1; }
done
if target/test_join native "$D/off" 1 1 >/dev/null 2>"$D/err"; then echo "FAIL: a polygon outside the tiles is not an error"; exit 1; fi
grep -q 'do not cover' "$D/err" || { cat "$D/err"; echo "FAIL: wrong error for a polygon outside the tiles"; exit 1; }
echo "join: geos, native and raster agree ($ref)"
