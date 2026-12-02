-- Real Places (OpenStreetMap) often have no known price: NULL means unknown and is omitted on the wire.
ALTER TABLE places
    ALTER COLUMN est_cost DROP NOT NULL,
    ALTER COLUMN price_min DROP NOT NULL,
    ALTER COLUMN price_min DROP DEFAULT,
    ALTER COLUMN price_max DROP NOT NULL,
    ALTER COLUMN price_max DROP DEFAULT;
