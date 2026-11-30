# 02: Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**What to build:** `Traveler` enters `Destination`, `days`, `BudgetMode`, `preferences`; Flutter shows day-by-day `Itinerary`; Rust reads pre-indexed `Place`, returns grounded `place_id`s, no invented names/coordinates/prices, `est_cost` recompute, stable serde contract, tests.

**Blocked by:** 01 Prefactor scaffold + test commands

**Status:** done

- [x] `POST /api/itineraries/generate` accepts `Destination`, `days`, `BudgetMode`, `preferences`; Flutter input + day-by-day `Itinerary`; Rust reads pre-indexed `Place`; output `place_id`s only from DB; no invented `Place` names/coordinates/`Review`/prices; `est_cost` + total recomputed server-side; stable Rust↔Flutter serde API; API + Flutter + external-behavior tests; first working slice for one `Destination`.

## Comments

- **2026-11-30:** Implemented MVP vertical slice for `Destination` `da-lat` (Đà Lạt) on branch `feature/core-itinerary-generate-mvp` using the spec-recommended seams (`POST /api/itineraries/generate` against seeded PostgreSQL + PostGIS, and Flutter `ItineraryPlannerScreen` with injected `ItineraryApiClient`).
  - Added PostGIS migrations (`0001_init.sql`, `0002_seed_da_lat.sql`), Rust Axum endpoint + DB grounding + server-side `est_cost` recomputation (`backend/src/domain.rs`, `backend/src/lib.rs`, `backend/src/main.rs`), and Flutter models/client/screen (`app/lib/models/itinerary.dart`, `app/lib/services/itinerary_api_client.dart`, `app/lib/screens/itinerary_planner_screen.dart`).
  - Verified with `powershell -NoProfile -ExecutionPolicy Bypass -File tool\smoke.ps1`: PostGIS `3.7`, `flutter analyze` (0 issues), `flutter test` (5/5 passed), `flutter build apk --debug`, `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test` (4/4 integration tests passed), `cargo run --quiet -- --smoke-check`.
  - Deferred to follow-up tickets: itemized movement/ticket/food breakdown & deeper `saving`/`comfort` calibration (Ticket 03), `Review`/`ReviewChunk` evidence (Ticket 04), PostGIS geo-clustering & route map (Ticket 05), structured LLM + fallback (Ticket 06), offline snapshots (Ticket 07).
