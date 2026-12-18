-- Original "June city performance" report, as first written.
-- Problems: DATE() on the column blocks index use, and a correlated
-- subquery runs once per delivery row.
SELECT
    c.name                                   AS city,
    d.status,
    COUNT(*)                                 AS deliveries,
    ROUND(SUM(d.fee_cents) / 100.0, 2)       AS fees_usd,
    SUM((SELECT COUNT(*)
         FROM courier_events e
         WHERE e.delivery_id = d.delivery_id
           AND e.event_type = 'delay'))      AS delay_events,
    ROUND(AVG((SELECT SUM(e.minutes)
               FROM courier_events e
               WHERE e.delivery_id = d.delivery_id
                 AND e.event_type = 'delay')), 2) AS avg_delay_minutes
FROM deliveries d
JOIN cities c ON c.city_id = d.city_id
WHERE d.status IN ('delivered', 'refunded')
  AND DATE(d.placed_at AT TIME ZONE 'UTC') >= DATE '2026-06-01'
  AND DATE(d.placed_at AT TIME ZONE 'UTC') <= DATE '2026-06-30'
GROUP BY c.name, d.status
ORDER BY fees_usd DESC, city;
