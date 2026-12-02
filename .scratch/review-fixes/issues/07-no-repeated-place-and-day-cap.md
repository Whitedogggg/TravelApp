# 07: No repeated Place and a per-Destination day cap

**What to build:** A `Place` appears at most once per `Itinerary` (the chosen lodging excepted). The server knows the maximum number of days each `Destination` can fill without repeats, exposes it on the destinations API, rejects longer requests with a clear message, and the day selector in the app is capped at that maximum.

**Blocked by:** 06

**Status:** ready-for-agent

- [ ] Rust API seam: for every seeded `Destination` and every allowed day count, no non-lodging `place_id` repeats
- [ ] Requesting more days than the `Destination` maximum returns a clear 4xx error
- [ ] Destinations API returns the maximum days per `Destination`
- [ ] Flutter seam: day selector cannot exceed the selected `Destination`'s maximum and explains why
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments