# 04: `Review` + `ReviewChunk` evidence + source/attribution

**What to build:** cleaned `Review`, `ReviewChunk`, highlighted food/cost tips, source link + attribution, `Review` summary on each `Place`, no invented `Review`, API + Flutter + tests.

**Blocked by:** 02 Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**Status:** done

- [x] `Review` attached to `Place`; `ReviewChunk` cleaned + deduped; highlighted food/cost tip/experience; source link + attribution retained; `Review` summary visible; no invented `Review`; unknown facts omitted or marked unverified; API + Flutter + tests.

## Comments

- **2026-11-30:** Implemented Ticket 04 (`Review` + `ReviewChunk` evidence + source/attribution).
  - Added migration [`backend/migrations/0004_reviews_and_review_chunks.sql`](backend/migrations/0004_reviews_and_review_chunks.sql) with `reviews` and `review_chunks` tables (composite FK `(review_id, place_id)` preventing cross-`Place` mismatches, `(place_id, content_hash)` dedup constraint, and pre-indexed `da-lat` records marked `is_verified = FALSE` until live ingestion in Ticket 09).
  - Updated [`backend/src/domain.rs`](backend/src/domain.rs) and [`backend/src/lib.rs`](backend/src/lib.rs) to load pre-indexed `ReviewChunk`s per `Destination`, clean text (preserving numeric tokens like `#1` and `attribution`), deduplicate chunks/highlights/source URLs, prioritize relevant chunks by `BudgetMode`/`preferences`, omit unknown fields, mark unverified status via `ReviewVerificationStatus`, and never invent a `Review` when DB has none.
  - Updated Flutter [`app/lib/models/itinerary.dart`](app/lib/models/itinerary.dart) and [`app/lib/screens/itinerary_planner_screen.dart`](app/lib/screens/itinerary_planner_screen.dart) to render `PlaceReviewSummary`, highlighted foods, cost tips, experience notes, `Chưa kiểm chứng` badge when unverified, honest empty state when absent, and copyable source link + attribution.
  - Verified with `tool\smoke.ps1` (PostGIS `3.7`, `flutter analyze`, `flutter test` 6/6, `flutter build apk --debug`, `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test` 8/8, `cargo run --quiet -- --smoke-check`) and parallel `/code-review` (Standards + Spec).
