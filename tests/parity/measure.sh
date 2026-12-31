#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p target
"${ZC:-../zenc/zc}" build tests/parity/measure.zc --release -q -o target/measure-check -I.
python3 tests/parity/measure.py target/measure-check
