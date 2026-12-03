# 12: Real data for Đà Lạt (OSM Places + approved TikTok Reviews)

**What to build:** Đà Lạt gets real `Place`s from OpenStreetMap through the Overpass connector (with ODbL attribution, `PlaceType`, `BudgetTier` and price range) and ~20–30 real public TikTok `Review`s that the user approved, ingested through the curated feed. The YouTube connector uses the requested `Destination` centre.

**Blocked by:** 10

**Status:** done

**Human step:** the agent proposes candidate TikTok links per `Place` from public web results; the user approves the list before ingestion. Pause and ask; do not ingest unapproved links.

- [x] Overpass ingestion for Đà Lạt produces attributed `Place`s covering eating, sightseeing, lodging and cafe, each with `BudgetTier` and price range
- [x] Candidate TikTok list presented to the user; only approved links are in the curated feed
- [x] Generating a Đà Lạt `Itinerary` uses real `Place`s and shows real TikTok `Review`s with working original links
- [x] Worker seam: YouTube connector uses the requested `Destination` centre (test with a non-Đà Lạt `Destination`)
- [x] `tool/smoke.ps1` passes

## Comments

- Inputs in `data/da-lat/` (Overpass query, Nominatim-found OSM `Place`s, curated TikTok feed, load command in its README and AGENTS.md). One live Overpass request (after 502 backoff) + 10 Nominatim lookups ≥1.5 s apart.
- Loaded `Place`s (`is_sample = false`, ODbL attribution per `Place`): 942 = eating 324, cafe 242, lodging 316 (saving 111 / moderate 198 / comfort 7), sightseeing 60. Price range is only set when OSM states it (4 `Place`s); otherwise it stays unknown (migration 0008 makes price columns nullable, wire omits them, cost label adds "Chưa gồm các địa điểm chưa rõ giá."). `BudgetTier` for unknown prices: lodging from `tourism` kind/stars, else `moderate`.
- TikTok `Review`s ingested: 16 of the 25 approved links (all with `embed_id`, `is_verified = false`). Dropped 9 because their `Place` is neither in the Overpass result nor found by Nominatim: Tao Ngộ 30 Bùi Thị Xuân (@trainghiemcungnga/7394408778856221970), Tao Ngộ Phan Chu Trinh (@henryhaydi/7604112052512214279), Bánh căn Cô Hải (@qmthau/7250074931726257413), Bánh căn Cô Thương (@ghiendulich.anchoi/7471603384752164114), Bánh tráng nướng Cô Hạnh (@dattr.1/7517988888128851207), Bánh tráng nướng Cô Mai (@qmthau/7249597554650778885), Túi Mơ To (@trongtamdalat/7350587251967003912, @hachireview74/7400276396662131976, @coffeewithbeann_/7283400478702980353).
- Once a `Destination` has real `Place`s, sample `Place`s/`Review`s drop out of itinerary generation and the `Video` feed; the feed also skips OSM attribution rows. Ingestion no longer merges real data into sample `Place`s, and OSM records only merge by name when within 120 m.
- Verified via API on `travelapp_rf12`: 2-day Đà Lạt `Itinerary` (saving and comfort) has only `is_sample = false` stops; `/api/destinations/da-lat/reviews` returns the 16 TikTok `Review`s with embed ids.
