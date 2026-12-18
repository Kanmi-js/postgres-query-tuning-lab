-- Deterministic synthetic data: 12 cities, 300k deliveries over 2026, ~750k courier events
SELECT setseed(0.42);

INSERT INTO cities (city_id, name)
SELECT g, (ARRAY['Lagos','Abuja','Ibadan','Accra','Nairobi','Kigali',
                 'Cape Town','Cairo','Casablanca','Dakar','Kampala','Lusaka'])[g]
FROM generate_series(1, 12) g;

INSERT INTO deliveries (city_id, restaurant_id, status, placed_at, fee_cents, tip_cents)
SELECT 1 + floor(random() * 12)::int,
       1 + floor(random() * 2000)::int,
       CASE WHEN r < 0.80 THEN 'delivered'
            WHEN r < 0.88 THEN 'refunded'
            WHEN r < 0.97 THEN 'cancelled'
            ELSE 'in_transit' END,
       timestamptz '2026-01-01 00:00:00+00' + random() * interval '365 days',
       300 + floor(random() * 1700)::int,
       floor(random() * 500)::int
FROM (SELECT random() AS r FROM generate_series(1, 300000)) s;

-- pickup + dropoff for every delivery, plus a delay event for ~25%
INSERT INTO courier_events (delivery_id, event_type, event_at, minutes)
SELECT d.delivery_id, e.event_type, d.placed_at + e.off, e.minutes
FROM deliveries d
CROSS JOIN LATERAL (
    VALUES ('pickup',  interval '15 minutes', 0),
           ('dropoff', interval '40 minutes', 0)
) AS e(event_type, off, minutes);

INSERT INTO courier_events (delivery_id, event_type, event_at, minutes)
SELECT delivery_id, 'delay', placed_at + interval '25 minutes', 5 + floor(random() * 40)::int
FROM deliveries
WHERE random() < 0.25;

VACUUM ANALYZE;
