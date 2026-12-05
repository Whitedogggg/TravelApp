# 15: Curated prices for the most popular Đà Lạt Places

**What to build:** A curator adds a price range (`price_min`/`price_max`, VND per person, or per room for lodging) and the matching `BudgetTier` for the ~50 most popular Đà Lạt `Place`s through the curated feed, so they stop showing "Chưa rõ giá" and count toward `Itinerary` cost totals. Only OpenStreetMap-stated prices exist today (4 of 942 `Place`s); every other `Place` shows "Chưa rõ giá" and its `BudgetTier` is an ingestion default that the app does not display.

**Blocked by:** None

**Status:** ready-for-agent

**Human step:** the agent proposes the ~50 `Place`s (those with approved TikTok `Review`s first, then well-known sightseeing, eating and cafe `Place`s) with a price range and its public source per `Place`; the curator approves the list before ingestion. Pause and ask; do not ingest unapproved prices.

- [ ] Curated price file in `data/da-lat/` (one entry per existing `place_id`: `price_min`, `price_max`, `budget_tier`, source note), loaded through the ingestion worker `--feed`
- [ ] Worker seam: a curated price for an existing `Place` updates its price range and `BudgetTier` (today a matched `Place` only merges tags); re-running the same file changes nothing
- [ ] Rust API seam: a priced Đà Lạt `Place` returns `price_min`/`price_max` on the places API and in generated `Itinerary` items, and its cost is no longer counted in "Chưa gồm N địa điểm chưa rõ giá"
- [ ] Flutter seam: a priced `Place` shows its `BudgetTier` label and "Khoảng giá" instead of "Chưa rõ giá"
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments
