# 08: Lodging hard-filtered by BudgetMode; deterministic planner is primary

**What to build:** `saving` never picks `comfort`-tier lodging and `comfort` never picks `saving`-tier lodging, guaranteed both on the deterministic planner and on any LLM output (validator rejects a wrong-tier lodging and falls back). Other `PlaceType`s keep scoring. The app works fully without any LLM key (ADR-0004 amended).

**Blocked by:** 05 (same cost/lodging code; sequenced to avoid conflicts)

**Status:** done

- [x] Rust API seam: for every seeded `Destination`, `saving` lodging tier is never `comfort` and `comfort` lodging tier is never `saving`
- [x] With a fake LLM proposing wrong-tier lodging, the response falls back to a valid plan and never contains that lodging
- [x] With no LLM key configured, generation succeeds through the deterministic planner
- [x] A `Destination` lacking any allowed-tier lodging returns a clear message instead of a wrong-tier pick
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

Lodging is filtered by `BudgetMode::allows_lodging_tier` in `generate_itinerary` before the deterministic planner and the LLM candidate set, so the LLM validator rejects wrong-tier lodging as an unknown `place_id` and falls back. If filters leave a multi-day trip without allowed-tier lodging, the API returns 404 with a clear message. Tests: `backend/tests/budget_mode_lodging_test.rs`.
