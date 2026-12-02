# 05: Number of travellers and correct trip cost

**What to build:** `Traveler` enters how many people are travelling (default 2). Food and ticket costs scale with the group, lodging is priced per room (rooms = travellers ÷ 2 rounded up), an N-day trip counts N−1 nights, and the last day has no lodging stop. Totals are recomputed server-side and labelled "cho N người".

**Blocked by:** None (can start immediately)

**Status:** done

- [x] Rust API seam: 1-day trip has zero lodging cost and no lodging stop; 3-day trip has exactly 2 nights
- [x] Rust API seam: food/ticket totals scale linearly with travellers; lodging scales with rooms (1 person = 1 room, 3 people = 2 rooms)
- [x] Request rejects travellers outside the allowed bound with a clear error; omitted travellers defaults to 2
- [x] Response carries travellers; snapshot round-trip keeps it
- [x] Flutter seam: travellers input sent in the request; totals show "cho N người"; estimate disclaimer kept
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

- Wire field `travelers` (1..=20, default 2) on request and `Itinerary` (also in the cache key). `CostBreakdown::add_item` scales food/tickets by travelers and lodging by ceil(travelers/2) rooms; `hydrate_selected_itinerary` drops any last-day lodging stop (deterministic and LLM output alike) and keeps the previous night's lodging as the movement anchor. `cost_label` appends "Tổng cho N người."; Flutter adds a "Số người" dropdown and shows "Tổng dự kiến cho N người".
- Legacy tests updated for the new model (1-day trips have no lodging; LLM-proposed last-day lodging is dropped). New tests: `backend/tests/trip_cost_test.rs`, plus two in `app/test/itinerary_planner_test.dart`.
