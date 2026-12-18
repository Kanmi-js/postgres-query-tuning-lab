-- Proves the tuned report returns exactly the same rows as the original.
-- Both counts must be 0.
CREATE TEMP VIEW original_report AS
SELECT c.name AS city, d.status, COUNT(*) AS deliveries,
       ROUND(SUM(d.fee_cents) / 100.0, 2) AS fees_usd,
       SUM((SELECT COUNT(*) FROM courier_events e
            WHERE e.delivery_id = d.delivery_id AND e.event_type = 'delay')) AS delay_events,
       ROUND(AVG((SELECT SUM(e.minutes) FROM courier_events e
                  WHERE e.delivery_id = d.delivery_id AND e.event_type = 'delay')), 2) AS avg_delay_minutes
FROM deliveries d JOIN cities c ON c.city_id = d.city_id
WHERE d.status IN ('delivered', 'refunded')
  AND DATE(d.placed_at AT TIME ZONE 'UTC') >= DATE '2026-06-01'
  AND DATE(d.placed_at AT TIME ZONE 'UTC') <= DATE '2026-06-30'
GROUP BY c.name, d.status;

CREATE TEMP VIEW tuned_report AS
SELECT c.name AS city, d.status, COUNT(*) AS deliveries,
       ROUND(SUM(d.fee_cents) / 100.0, 2) AS fees_usd,
       SUM(dl.delay_events) AS delay_events,
       ROUND(AVG(dl.delay_minutes), 2) AS avg_delay_minutes
FROM deliveries d
JOIN cities c ON c.city_id = d.city_id
CROSS JOIN LATERAL (
    SELECT COUNT(*) AS delay_events, SUM(e.minutes) AS delay_minutes
    FROM courier_events e
    WHERE e.delivery_id = d.delivery_id AND e.event_type = 'delay'
) dl
WHERE d.status IN ('delivered', 'refunded')
  AND d.placed_at >= TIMESTAMPTZ '2026-06-01 00:00:00+00'
  AND d.placed_at <  TIMESTAMPTZ '2026-07-01 00:00:00+00'
GROUP BY c.name, d.status;

SELECT
  (SELECT COUNT(*) FROM (SELECT * FROM original_report EXCEPT ALL SELECT * FROM tuned_report) a) AS only_in_original,
  (SELECT COUNT(*) FROM (SELECT * FROM tuned_report EXCEPT ALL SELECT * FROM original_report) b) AS only_in_tuned,
  (SELECT COUNT(*) FROM original_report) AS original_rows;
