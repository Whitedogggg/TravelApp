# 10: Curated TikTok Review ingestion through oEmbed

**What to build:** A curator lists public TikTok links per `Place` with an optional TravelApp note (food highlights, cost tip, experience). The ingestion worker resolves each link through TikTok oEmbed for video id, creator handle, thumbnail and caption, stores the curator note separately, and the review feed returns them. The app shows the thumbnail, the creator caption as the creator's words, and the note under "Ghi chú của TravelApp" next to the original link (ADR-0006).

**Blocked by:** 09

**Status:** done

- [x] Worker seam: curated feed fixture + fake oEmbed server (injected base URL) upserts `Review`s with author, thumbnail, caption and embed id
- [x] Curator note stored and returned separately from creator caption
- [x] Non-TikTok/malformed links and failed oEmbed lookups are skipped and reported; re-running the same feed changes nothing
- [x] Rust API seam: feed items carry embed id, thumbnail URL, caption, curator note
- [x] Flutter seam: card shows thumbnail and caption; "Ghi chú của TravelApp" section is visually separate and always next to the original link
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

- Worker: `ingestion_worker --once --tiktok-feed <file.json>` (oEmbed base via `TIKTOK_OEMBED_URL`, default `https://www.tiktok.com/oembed`). Entry format: `{ "place_id": "...", "url": "https://www.tiktok.com/@handle/video/<id>", "curator_note": "...optional" }`.
- Migration 0007 adds `embed_id`, `thumbnail_url`, `caption`, `curator_note` to `reviews`; ingested rows are `is_sample = false`, `is_verified = false`, and listed in the feed even without chunks.
- Live TikTok oEmbed returns only `html` + `embed_product_id` (even for a fabricated id): author/title/thumbnail are optional, handle/id fall back to the URL, and a 200 is not proof the video exists, so rows stay unverified and rely on human approval of the curated feed. Fixture covers that minimal shape.
