-- Seed rows from 0002-0005 are dev sample data (Dữ liệu mẫu), not real content.
-- Every row present when this runs came from those seed migrations; real data arrives later via ingestion
-- with is_sample = FALSE (column default).
ALTER TABLE places ADD COLUMN IF NOT EXISTS is_sample BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE reviews ADD COLUMN IF NOT EXISTS is_sample BOOLEAN NOT NULL DEFAULT FALSE;

UPDATE places SET is_sample = TRUE;

-- Invented lodging names become obviously synthetic.
UPDATE places
SET name = 'Chỗ ở mẫu ' || CASE budget_tier
    WHEN 'saving' THEN 'Tiết kiệm'
    WHEN 'moderate' THEN 'Vừa'
    ELSE 'Thoải mái'
END
WHERE place_type = 'lodging';

-- Real-looking TikTok/YouTube links and creator handles become obviously fake.
UPDATE reviews
SET is_sample = TRUE,
    source_url = 'https://example.com/du-lieu-mau/' || review_id,
    attribution = '@du_lieu_mau (Dữ liệu mẫu)';
