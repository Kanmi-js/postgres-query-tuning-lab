-- Food-delivery reporting schema (synthetic, for benchmarking only)
DROP TABLE IF EXISTS courier_events, deliveries, cities CASCADE;

CREATE TABLE cities (
    city_id  int PRIMARY KEY,
    name     text NOT NULL
);

CREATE TABLE deliveries (
    delivery_id    bigserial PRIMARY KEY,
    city_id        int NOT NULL REFERENCES cities(city_id),
    restaurant_id  int NOT NULL,
    status         text NOT NULL CHECK (status IN ('delivered','refunded','cancelled','in_transit')),
    placed_at      timestamptz NOT NULL,
    fee_cents      int NOT NULL,
    tip_cents      int NOT NULL DEFAULT 0
);

CREATE TABLE courier_events (
    event_id     bigserial PRIMARY KEY,
    delivery_id  bigint NOT NULL REFERENCES deliveries(delivery_id),
    event_type   text NOT NULL CHECK (event_type IN ('pickup','dropoff','delay')),
    event_at     timestamptz NOT NULL,
    minutes      int NOT NULL DEFAULT 0
);

-- Indexes that a typical first version of the app already had
CREATE INDEX idx_deliveries_city        ON deliveries (city_id);
CREATE INDEX idx_courier_events_delivery ON courier_events (delivery_id);
