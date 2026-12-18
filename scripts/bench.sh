#!/usr/bin/env bash
# Usage: scripts/bench.sh <query.sql> [runs]
# Prints the median Execution Time of EXPLAIN (ANALYZE, BUFFERS) over N runs.
set -euo pipefail
q="$1"; runs="${2:-7}"
PSQL="${PSQL:-psql -X -q -d lab}"
body="$(grep -v '^--' "$q")"
for _ in $(seq "$runs"); do
  $PSQL -c "EXPLAIN (ANALYZE, BUFFERS) ${body%;}" | awk '/Execution Time/ {print $3}'
done | sort -n | awk '{a[NR]=$1} END {printf "median %.1f ms over %d runs\n", a[int((NR+1)/2)], NR}'
