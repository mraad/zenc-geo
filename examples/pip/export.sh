#!/usr/bin/env bash
# Makes zones.csv and points.csv for pip.zc from two GeoParquet files, with DuckDB:
#
#   examples/pip/export.sh Polygons.parquet Points.parquet data/pip [step]
#
# It takes each point whose OBJECTID is a multiple of step (500), so the sample is always the same.
# The columns are those of the time zone data. For other data, change the names in the two queries.
set -euo pipefail
[ $# -ge 3 ] || { sed -n '2,7s/^# \{0,1\}//p' "$0"; exit 1; }
polygons=$1 points=$2 out=$3 step=${4:-500}
mkdir -p "$out"
duckdb -bail <<SQL
INSTALL spatial; LOAD spatial;
COPY (SELECT OBJECTID AS id, TZID AS name, hex(ST_AsWKB(Shape::GEOMETRY)) AS wkb
	FROM '$polygons' ORDER BY OBJECTID) TO '$out/zones.csv' (HEADER);
COPY (SELECT OBJECTID AS id, POLY_OID::BIGINT AS label, hex(ST_AsWKB(Shape::GEOMETRY)) AS wkb
	FROM '$points' WHERE OBJECTID % $step = 0 ORDER BY OBJECTID) TO '$out/points.csv' (HEADER);
SQL
