# 07: No repeated Place and a per-Destination day cap

**What to build:** A `Place` appears at most once per `Itinerary` (the chosen lodging excepted). The server knows the maximum number of days each `Destination` can fill without repeats, exposes it on the destinations API, rejects longer requests with a clear message, and the day selector in the app is capped at that maximum.

**Blocked by:** 06

**Status:** done

- [x] Rust API seam: for every seeded `Destination` and every allowed day count, no non-lodging `place_id` repeats
- [x] Requesting more days than the `Destination` maximum returns a clear 4xx error
- [x] Destinations API returns the maximum days per `Destination`
- [x] Flutter seam: day selector cannot exceed the selected `Destination`'s maximum and explains why
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

Planner (`plan_grounded_days`) never reuses a non-lodging `Place`; optional stops (afternoon sightseeing fallback, dinner) only take what later days can spare, and dinner skips the opposite-end `BudgetTier`. The LLM validator now always rejects cross-day repeats.
`max_itinerary_days` replans 1..=14 days until a day lacks a meal or a sightseeing/cafe stop; `generate` rejects longer requests with 400 "supports at most N days", and `GET /api/destinations` exposes `max_days` (min over both `BudgetMode`s after the lodging hard filter; 1 if a mode has no allowed lodging).
Flutter caps "Số ngày" at `maxDays` and explains the cap. Tests: `backend/tests/no_repeat_day_cap_test.rs`, `app/test/vietnam_expansion_test.dart`; `trip_cost_test` fixture grew, Vietnam test comfort/saving ratio relaxed to 1.5x.