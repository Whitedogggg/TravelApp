CREATE TABLE IF NOT EXISTS destinations (
    destination_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    province TEXT NOT NULL,
    center GEOGRAPHY(POINT, 4326) NOT NULL
);

CREATE TABLE IF NOT EXISTS places (
    place_id TEXT PRIMARY KEY,
    destination_id TEXT NOT NULL REFERENCES destinations(destination_id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    place_type TEXT NOT NULL CHECK (place_type IN ('eating', 'sightseeing', 'lodging', 'cafe')),
    budget_tier TEXT NOT NULL CHECK (budget_tier IN ('saving', 'moderate', 'comfort')),
    est_cost BIGINT NOT NULL CHECK (est_cost >= 0),
    avg_duration_mins INTEGER NOT NULL CHECK (avg_duration_mins > 0),
    coords GEOGRAPHY(POINT, 4326) NOT NULL,
    tags TEXT[] NOT NULL DEFAULT '{}'
);

CREATE INDEX IF NOT EXISTS idx_places_destination_id ON places (destination_id);
CREATE INDEX IF NOT EXISTS idx_places_dest_type_tier ON places (destination_id, place_type, budget_tier);
CREATE INDEX IF NOT EXISTS idx_places_coords_gist ON places USING GIST (coords);
