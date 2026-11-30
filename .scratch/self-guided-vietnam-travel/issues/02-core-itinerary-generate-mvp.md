# 02: Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**What to build:** `Traveler` enters `Destination`, `days`, `BudgetMode`, `preferences`; Flutter shows day-by-day `Itinerary`; Rust reads pre-indexed `Place`, returns grounded `place_id`s, no invented names/coordinates/prices, `est_cost` recompute, stable serde contract, tests.

**Blocked by:** 01 Prefactor scaffold + test commands

**Status:** ready-for-agent

- [ ] `POST /api/itineraries/generate` accepts `Destination`, `days`, `BudgetMode`, `preferences`; Flutter input + day-by-day `Itinerary`; Rust reads pre-indexed `Place`; output `place_id`s only from DB; no invented `Place` names/coordinates/`Review`/prices; `est_cost` + total recomputed server-side; stable Rust↔Flutter serde API; API + Flutter + external-behavior tests; first working slice for one `Destination`.

## Comments
