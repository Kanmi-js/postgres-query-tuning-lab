#!/usr/bin/env bash
# Rebuilds the dataset and reproduces every benchmark in the README.
# Needs a running PostgreSQL 16 (docker compose up -d) and psql on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
export PSQL="${PSQL:-psql -X -q -h localhost -U postgres -d lab}"
RUNS="${RUNS:-7}"

echo "Loading schema and seed data..."
$PSQL -f sql/01_schema.sql >/dev/null
$PSQL -f sql/02_seed.sql   >/dev/null

{
  echo "| Stage | Query | Indexes | Median execution time |"
  echo "|---|---|---|---|"
  echo "| 0 | Original | Initial | $(scripts/bench.sh sql/10_report_original.sql "$RUNS" | awk '{print $2" ms"}') |"
  echo "| 1 | Sargable date range | Initial | $(scripts/bench.sh sql/11_report_sargable.sql "$RUNS" | awk '{print $2" ms"}') |"
  echo "| 2 | Tuned (sargable + LATERAL) | Initial | $(scripts/bench.sh sql/21_report_tuned.sql "$RUNS" | awk '{print $2" ms"}') |"
  $PSQL -f sql/20_indexes.sql >/dev/null
  echo "| 3 | Original | + covering & partial | $(scripts/bench.sh sql/10_report_original.sql "$RUNS" | awk '{print $2" ms"}') |"
  echo "| 4 | Sargable date range | + covering & partial | $(scripts/bench.sh sql/11_report_sargable.sql "$RUNS" | awk '{print $2" ms"}') |"
  echo "| 5 | Tuned (sargable + LATERAL) | + covering & partial | $(scripts/bench.sh sql/21_report_tuned.sql "$RUNS" | awk '{print $2" ms"}') |"
} | tee results/benchmarks.md

echo
echo "Equivalence check (both counts must be 0):"
$PSQL -f sql/30_equivalence_check.sql
