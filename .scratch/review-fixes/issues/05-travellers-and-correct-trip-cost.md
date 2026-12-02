# 05: Number of travellers and correct trip cost

**What to build:** `Traveler` enters how many people are travelling (default 2). Food and ticket costs scale with the group, lodging is priced per room (rooms = travellers ÷ 2 rounded up), an N-day trip counts N−1 nights, and the last day has no lodging stop. Totals are recomputed server-side and labelled "cho N người".

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Rust API seam: 1-day trip has zero lodging cost and no lodging stop; 3-day trip has exactly 2 nights
- [ ] Rust API seam: food/ticket totals scale linearly with travellers; lodging scales with rooms (1 person = 1 room, 3 people = 2 rooms)
- [ ] Request rejects travellers outside the allowed bound with a clear error; omitted travellers defaults to 2
- [ ] Response carries travellers; snapshot round-trip keeps it
- [ ] Flutter seam: travellers input sent in the request; totals show "cho N người"; estimate disclaimer kept
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments