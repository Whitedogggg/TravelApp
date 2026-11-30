# 03: `BudgetMode=saving|comfort` + preferences + materially different cost output

**What to build:** `saving` vs `comfort` changes filtering/ordering/prompts/results; per-item + total `est_cost`, currency, `BudgetTier` vs `BudgetMode` not conflated; Flutter control + server invariants + tests.

**Blocked by:** 02 Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**Status:** done

- [x] `BudgetMode=saving|comfort`; preferences separate; `BudgetTier=saving|moderate|comfort` not conflated; `saving` prioritizes cheap food/lodging/tickets/compact movement/`saving`/`moderate` `Place`s; `comfort` prioritizes comfort/convenience/rest/quality; `saving` vs `comfort` outputs differ materially; per-item + total `est_cost`, currency, `BudgetTier` shown; `est_cost` labeled estimate not guaranteed price; Flutter `BudgetMode` control + server invariants + tests.

## Comments

- **2026-11-30:** Implemented Ticket 03 (`BudgetMode=saving|comfort`, independent preferences, non-conflated `BudgetTier`, itemized cost breakdown, and materially different outputs).
  - Added migration [`backend/migrations/0003_budget_price_range_and_tags.sql`](backend/migrations/0003_budget_price_range_and_tags.sql) for `places.price_min`/`price_max`, `lodging_quality`/`total_comfort` tags, and `comfort`-tier `da-lat` `Place` records.
  - Updated [`backend/src/domain.rs`](backend/src/domain.rs) and [`backend/src/lib.rs`](backend/src/lib.rs) so `saving` vs `comfort` drives tier scoring, compact vs unhurried ordering, distance-based `MovementMode`/`movement_est_cost`, `CostBreakdown` (`food`, `tickets`, `movement`, `lodging`), and `cost_label` estimate disclaimer without conflating `BudgetTier` and `BudgetMode`.
  - Updated Flutter [`app/lib/models/itinerary.dart`](app/lib/models/itinerary.dart) and [`app/lib/screens/itinerary_planner_screen.dart`](app/lib/screens/itinerary_planner_screen.dart) with `SegmentedButton<BudgetMode>`, 6 independent preference chips, total + per-day `CostBreakdown` chips, per-item `BudgetTier`, price range, movement estimate, and estimate disclaimer.
  - Verified with `tool\smoke.ps1` (PostGIS `3.7`, `flutter analyze`, `flutter test` 5/5, `flutter build apk --debug`, `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test` 5/5, `cargo run --quiet -- --smoke-check`).
  - Note: LLM prompt selection wiring remains scoped to Ticket 06.
