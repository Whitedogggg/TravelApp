-- Curated TikTok Reviews (ADR-0006): oEmbed fields plus the curator's own note, kept apart from the creator caption.
ALTER TABLE reviews ADD COLUMN IF NOT EXISTS embed_id TEXT;
ALTER TABLE reviews ADD COLUMN IF NOT EXISTS thumbnail_url TEXT;
ALTER TABLE reviews ADD COLUMN IF NOT EXISTS caption TEXT;
ALTER TABLE reviews ADD COLUMN IF NOT EXISTS curator_note TEXT;
