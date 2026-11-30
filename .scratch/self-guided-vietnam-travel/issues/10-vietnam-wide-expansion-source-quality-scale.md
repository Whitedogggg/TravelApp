# 10: Vietnam-wide expansion + source quality + scale

**What to build:** Vietnam-wide `Destination` coverage, paging compact payloads, source-quality limits, unverified marking, one-slice → all `Destination`s, safe unknowns, still no fake precision, tests; optional normalized cache only after safe need, no Redis default.

**Blocked by:** 03 `BudgetMode=saving|comfort` + preferences + materially different cost output; 05 PostGIS `Destination`/`Place` filtering + clustering + ordered route map; 06 Structured-output LLM + AI guardrail + safe non-AI fallback + no PII; 09 Separate offline ingestion worker + permitted source + dedup

**Status:** done

- [x] Vietnam-wide `Destination` coverage; one vertical slice → expand all `Destination`s; paging + compact payloads; source-quality limits visible; unknown facts omitted/marked unverified; no fake precision; no invented `Place`/`Review`/price; normalized cache optional only after safe measured need; no Redis default; no pgvector default; tests.

## Comments

- Added `backend/migrations/0005_vietnam_destinations_and_quality.sql` (LF-only) expanding `destinations`, `places`, `reviews`, and `review_chunks` across North, Central, and South Vietnam (`ha-noi`, `sa-pa`, `hue`, `da-nang`, `hoi-an`, `nha-trang`, `ho-chi-minh`, `phu-quoc`, alongside `da-lat`) with all seeded social/video `Review` records honestly marked `is_verified = FALSE`.
- Added `backend/src/destinations_api.rs` (`GET /api/destinations` and `GET /api/destinations/{destination_id}/places`) returning compact paginated `DestinationsPage` and `PlacesPage` payloads with `place_type`/`budget_tier` filtering, honest verification flags, and `source_quality_note` when coverage is unverified or sparse; added `source_quality_note` to `Itinerary` when stops lack verified `Review` coverage.
- Added `backend/src/cache.rs` providing an in-process short-TTL `ItineraryTemplateCache` keyed strictly on normalized non-PII request parameters (no user ID, no PII, no Redis).
- Added `app/lib/models/destination.dart`, `DestinationsApiClient` in `app/lib/services/itinerary_api_client.dart`, nullable `sourceQualityNote` on `Itinerary`, and Vietnam-wide `Destination` loading/fallback + `sourceQualityNote` rendering in `ItineraryPlannerScreen`.
- Verified via `backend/tests/vietnam_expansion_test.rs` and `app/test/vietnam_expansion_test.dart`, plus full `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`, `flutter analyze`, `flutter test`, migration LF check, and `GLOSSARY.md` `_Avoid_` scan.
