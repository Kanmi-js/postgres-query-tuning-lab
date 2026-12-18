-- Tuned report: same output as 10_report_original.sql.
-- 1. Half-open UTC timestamptz range instead of DATE(): sargable.
-- 2. One LATERAL aggregate per delivery instead of two correlated subqueries.
SELECT
    c.name                                    AS city,
    d.status,
    COUNT(*)                                  AS deliveries,
    ROUND(SUM(d.fee_cents) / 100.0, 2)        AS fees_usd,
    SUM(dl.delay_events)                      AS delay_events,
    ROUND(AVG(dl.delay_minutes), 2)           AS avg_delay_minutes
FROM deliveries d
JOIN cities c ON c.city_id = d.city_id
CROSS JOIN LATERAL (
    SELECT COUNT(*)       AS delay_events,
           SUM(e.minutes) AS delay_minutes
    FROM courier_events e
    WHERE e.delivery_id = d.delivery_id
      AND e.event_type = 'delay'
) dl
WHERE d.status IN ('delivered', 'refunded')
  AND d.placed_at >= TIMESTAMPTZ '2026-06-01 00:00:00+00'
  AND d.placed_at <  TIMESTAMPTZ '2026-07-01 00:00:00+00'
GROUP BY c.name, d.status
ORDER BY fees_usd DESC, city;
