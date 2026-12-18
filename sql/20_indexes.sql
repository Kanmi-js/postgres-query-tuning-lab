-- Covering index for the report's filter + aggregates (enables index-only scans)
CREATE INDEX IF NOT EXISTS idx_deliveries_status_placed_inc
    ON deliveries (status, placed_at)
    INCLUDE (delivery_id, city_id, fee_cents);

-- Partial covering index: only delay events, which is all the report needs
CREATE INDEX IF NOT EXISTS idx_courier_events_delay
    ON courier_events (delivery_id)
    INCLUDE (minutes)
    WHERE event_type = 'delay';

VACUUM ANALYZE deliveries;
VACUUM ANALYZE courier_events;
