# 06: Day schedule with concrete start times

**What to build:** Every stop in the `Itinerary` has a concrete start time derived from a day start, each `Place`'s estimated duration and travel time from the previous stop. Meals land in meal windows, lodging at night, and the number of sightseeing stops per day adapts to how long they take.

**Blocked by:** 05

**Status:** ready-for-agent

- [ ] Rust API seam: start times strictly increase within a day and each next start >= previous start + duration + travel time
- [ ] Eating stops fall inside lunch/dinner windows; lodging stop (when present) is the last stop of the day
- [ ] A `Destination` with short sightseeing durations yields more sightseeing stops per day than one with long durations
- [ ] Wire contract adds the start time next to the typed `TimeSlot`; Flutter shows "HH:mm" per stop in Vietnamese
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments