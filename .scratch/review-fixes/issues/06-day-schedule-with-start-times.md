# 06: Day schedule with concrete start times

**What to build:** Every stop in the `Itinerary` has a concrete start time derived from a day start, each `Place`'s estimated duration and travel time from the previous stop. Meals land in meal windows, lodging at night, and the number of sightseeing stops per day adapts to how long they take.

**Blocked by:** 05

**Status:** done

- [x] Rust API seam: start times strictly increase within a day and each next start >= previous start + duration + travel time
- [x] Eating stops fall inside lunch/dinner windows; lodging stop (when present) is the last stop of the day
- [x] A `Destination` with short sightseeing durations yields more sightseeing stops per day than one with long durations
- [x] Wire contract adds the start time next to the typed `TimeSlot`; Flutter shows "HH:mm" per stop in Vietnamese
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

Done on `rf/06-day-schedule`: `ItineraryItem.start_time` ("HH:MM") is computed at hydration from 08:00 day start + `avg_duration_mins` + distance-based travel time, so LLM output gets times too; lunch opens 11:30, dinner 17:30, lodging 20:00.
The deterministic planner fills morning/afternoon sightseeing until the next meal window, capped to a fair share of fresh sightseeing per remaining day; filler stops skip the opposite-end `BudgetTier`. Lodging selection untouched (ticket 08).
Tests: `backend/tests/stop_start_times_test.rs`, Flutter "Bắt đầu lúc HH:mm" in `itinerary_planner_test.dart`.
