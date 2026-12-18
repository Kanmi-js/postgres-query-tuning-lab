# PostgreSQL Query Tuning Lab

A reproducible case study in tuning a slow reporting query on PostgreSQL 16, **without changing its results**.

The report answers a typical operations question for a food-delivery platform: *for June, per city and delivery status, how many deliveries, how much in fees, how many courier delay events, and the average delay?*

**Result: 159 ms → 40 ms (about 4× faster), shared buffers read 187k → 65k, verified to return identical rows.**

---

## Quick start

```bash
docker compose up -d                      # PostgreSQL 16 on localhost:5432 (password: postgres)
export PGPASSWORD=postgres
scripts/run_all.sh                        # loads data, runs every benchmark stage, checks equivalence
```

Everything is deterministic (`setseed(0.42)`): 12 cities, 300,000 deliveries across 2026, about 675,000 courier events.

## Repository layout

| Path | What it is |
|---|---|
| `sql/01_schema.sql` | Schema with the indexes a typical first version would have |
| `sql/02_seed.sql` | Deterministic synthetic data |
| `sql/10_report_original.sql` | The report as first written |
| `sql/11_report_sargable.sql` | Stage A: only the date filter fixed (to isolate its effect) |
| `sql/20_indexes.sql` | Covering index and partial covering index |
| `sql/21_report_tuned.sql` | The tuned report |
| `sql/30_equivalence_check.sql` | Proves original and tuned return the same rows (`EXCEPT ALL` both ways) |
| `scripts/bench.sh` | Median `EXPLAIN (ANALYZE, BUFFERS)` execution time over N runs |
| `scripts/run_all.sh` | Reproduces every number in this README |
| `results/` | Captured plans, benchmarks, equivalence output, index sizes |

## Results

Median of 7 runs, PostgreSQL 16, 2-vCPU machine (`results/benchmarks.md`):

| Stage | Query | Indexes | Median |
|---|---|---|---|
| 0 | Original | Initial | 159.4 ms |
| 1 | Sargable date range | Initial | 176.5 ms |
| 2 | Tuned (sargable + LATERAL) | Initial | 140.6 ms |
| 3 | Original | + covering & partial | 85.4 ms |
| 4 | Sargable date range | + covering & partial | 87.4 ms |
| 5 | **Tuned** | **+ covering & partial** | **40.0 ms** |

No single change gives the win: the query rewrite and the indexes only pay off **together** (stage 5).

## What was wrong with the original

```sql
WHERE DATE(d.placed_at AT TIME ZONE 'UTC') >= DATE '2026-06-01'
  AND DATE(d.placed_at AT TIME ZONE 'UTC') <= DATE '2026-06-30'
```

1. **Non-sargable filter.** Wrapping the column in `DATE()` hides it from any index on `placed_at`, so PostgreSQL scans all 300k deliveries and discards 278k (`Rows Removed by Filter`). It also **wrecks the row estimate**: the planner expected about **1,300** rows but got **21,666** (`results/01_original_plan.txt`, the `Gather Merge` node), a 16× misestimate that would push it towards bad join choices on bigger queries.
2. **Two correlated subqueries per row.** The delay count and the delay minutes are each computed by a separate subquery, so every matching delivery triggers two lookups in `courier_events`, against a general-purpose index that also holds every pickup and drop-off event.

Even after adding the new indexes, the original query still uses a **sequential scan** on `deliveries` (`results/02_original_plan_with_new_indexes.txt`): an index can't help a filter that hides the column.

## The fix

### 1. A half-open UTC range instead of `DATE()`

```sql
WHERE d.placed_at >= TIMESTAMPTZ '2026-06-01 00:00:00+00'
  AND d.placed_at <  TIMESTAMPTZ '2026-07-01 00:00:00+00'
```

- **Half-open (`<` the next month):** includes everything up to 23:59:59.999999 on June 30 with no edge cases, and works for any month length.
- **Explicit `+00`:** the original grouped days in UTC. A literal without an offset would be read in the *session's* time zone and silently shift the month boundary for users outside UTC.

On its own (stage 1) this is **not** faster: without a suitable index, the planner still scans the table. Its value is that it **lets the next step work** and fixes the row estimate.

### 2. A covering index for the filter

```sql
CREATE INDEX idx_deliveries_status_placed_inc
    ON deliveries (status, placed_at)
    INCLUDE (delivery_id, city_id, fee_cents);
```

- Key order `(status, placed_at)`: equality column first, range column second, so both conditions narrow the index range.
- `INCLUDE` carries every other column the report reads, so PostgreSQL answers from the index alone: **Index Only Scan, Heap Fetches: 0** (after `VACUUM` sets the visibility map).

### 3. A partial covering index for delay events

```sql
CREATE INDEX idx_courier_events_delay
    ON courier_events (delivery_id) INCLUDE (minutes)
    WHERE event_type = 'delay';
```

Only about 1 in 9 events is a delay. The partial index is **2.3 MB, against 12 MB** for the general `(delivery_id)` index (`results/06_index_sizes.txt`), so it stays hot in cache, and `INCLUDE (minutes)` makes the per-delivery lookup index-only too.

**Trade-off:** every index slows writes slightly. `courier_events` is append-heavy, but a small partial index only adds cost to delay inserts, which is acceptable for a report that ops runs daily.

### 4. One `LATERAL` aggregate instead of two correlated subqueries

```sql
CROSS JOIN LATERAL (
    SELECT COUNT(*) AS delay_events, SUM(e.minutes) AS delay_minutes
    FROM courier_events e
    WHERE e.delivery_id = d.delivery_id AND e.event_type = 'delay'
) dl
```

One index probe per delivery instead of two, and the same semantics:

- `COUNT(*)` returns **0** for deliveries without delays, matching the original subquery.
- `SUM(minutes)` returns **NULL** for those deliveries, so `AVG()` ignores them, exactly like the original. A `LEFT JOIN` with `COALESCE(..., 0)` on the minutes would have quietly **lowered** the average delay. The equivalence check guards against this.

I also tried a set-based version (pre-aggregating delay events for the month, then joining). It ran at about the same speed (46 ms), so I kept the simpler `LATERAL` form.

## Verification

`sql/30_equivalence_check.sql` runs both versions as views and compares them with `EXCEPT ALL` **in both directions**, which also catches duplicate-row differences:

```
 only_in_original | only_in_tuned | original_rows
------------------+---------------+---------------
                0 |             0 |            24
```

Sample output (`results/05_report_sample.txt`):

```
    city    |  status   | deliveries | fees_usd | delay_events | avg_delay_minutes
------------+-----------+------------+----------+--------------+-------------------
 Cairo      | delivered |       1713 | 19897.70 |          461 |             24.88
 Ibadan     | delivered |       1668 | 19310.03 |          429 |             24.82
 Kigali     | delivered |       1655 | 19302.31 |          437 |             24.65
```

## Notes on measurement

- Timings are medians of `EXPLAIN (ANALYZE, BUFFERS)` runs with a warm cache. `Buffers: shared hit` is the more stable signal across machines: **187,033 → 65,194**.
- `VACUUM ANALYZE` after building the indexes matters: without an up-to-date visibility map, "index-only" scans still visit the heap.
- Absolute times will differ on your machine; the relative improvement and the plan shapes are what to compare.

## License

MIT
