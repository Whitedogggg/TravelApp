-- A visit duration the source did not state is an ingestion default per PlaceType: flag it so the
-- app shows it as a general estimate instead of a fact.
ALTER TABLE places ADD COLUMN IF NOT EXISTS duration_is_estimate BOOLEAN NOT NULL DEFAULT FALSE;

-- Real (non-sample) Places ingested before this flag kept the PlaceType default duration.
UPDATE places SET duration_is_estimate = TRUE
WHERE NOT is_sample
  AND avg_duration_mins = CASE place_type
      WHEN 'eating' THEN 45
      WHEN 'cafe' THEN 60
      WHEN 'sightseeing' THEN 75
      WHEN 'lodging' THEN 480
  END;
