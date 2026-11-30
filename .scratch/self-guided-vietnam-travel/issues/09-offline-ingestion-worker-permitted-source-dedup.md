# 09: Separate offline ingestion worker + permitted source + dedup

**What to build:** background worker, periodic refresh, permitted source/API only/no ToS scraping, clean text, dedup `Place`/links, normalize `Destination`, classify `Place`/`BudgetTier`, extract cost/food tips, source + attribution, update pre-indexed `Place`/`ReviewChunk`, never block `/generate`, no pgvector default, tests.

**Blocked by:** 04 `Review` + `ReviewChunk` evidence + source/attribution

**Status:** done

- [x] separate background worker; periodic refresh; permitted sources/APIs only; no raw scrape; no ToS violation; no realtime ingestion in `/api/itineraries/generate`; clean text; dedup `Place`/links; normalize `Destination`; classify `Place`/`BudgetTier`; extract cost/food tips; source + attribution; update pre-indexed `Place`/`ReviewChunk`; no blocking core; no pgvector/Redis default; tests.

## Comments

- Implemented `backend/src/ingestion.rs` (`PermittedSourceConnector`, `CuratedPermittedFeedConnector`, `YouTubeDataApiConnector`, `OsmOverpassConnector`, `Destination` normalization, `PlaceType`/`BudgetTier` classification, text cleaning + deterministic SHA-256 `content_hash`, tip extraction, and idempotent PostgreSQL+PostGIS upserts with deduplication) and exposed `pub mod ingestion;` in `backend/src/lib.rs` without coupling `/api/itineraries/generate`.
- Added separate offline worker binary `backend/src/bin/ingestion_worker.rs` (`--once`, `--interval-secs`, `--feed`, `--youtube-query`, `--overpass-ql`, `--smoke-check`) and set `default-run = "backend"` in `backend/Cargo.toml`.
- Added integration tests in `backend/tests/ingestion_worker_test.rs` covering permitted-source enforcement, HTML/unpermitted source rejection, normalization/classification/tip extraction, mocked YouTube Data API v3 & OSM Overpass connectors, cross-run deduplication, `POST /api/itineraries/generate` compatibility, and `--once` worker binary execution.
