# 12: Real data for Đà Lạt (OSM Places + approved TikTok Reviews)

**What to build:** Đà Lạt gets real `Place`s from OpenStreetMap through the Overpass connector (with ODbL attribution, `PlaceType`, `BudgetTier` and price range) and ~20–30 real public TikTok `Review`s that the user approved, ingested through the curated feed. The YouTube connector uses the requested `Destination` centre.

**Blocked by:** 10

**Status:** ready-for-agent

**Human step:** the agent proposes candidate TikTok links per `Place` from public web results; the user approves the list before ingestion. Pause and ask; do not ingest unapproved links.

- [ ] Overpass ingestion for Đà Lạt produces attributed `Place`s covering eating, sightseeing, lodging and cafe, each with `BudgetTier` and price range
- [ ] Candidate TikTok list presented to the user; only approved links are in the curated feed
- [ ] Generating a Đà Lạt `Itinerary` uses real `Place`s and shows real TikTok `Review`s with working original links
- [ ] Worker seam: YouTube connector uses the requested `Destination` centre (test with a non-Đà Lạt `Destination`)
- [ ] `tool/smoke.ps1` passes

## Comments