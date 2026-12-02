# Self-guided Vietnam TravelApp

**Status:** done
**Type:** spec

## Problem Statement

`Traveler` planning independent travel in Vietnam has to manually compare `Destination`s and `Place`s, read scattered `Review`s from social/video platforms, understand costs, and build an `Itinerary` that fits time and budget. Existing suggestions are often too expensive, too comfortable, too cheap, badly sequenced, not grounded in real places, or not usable offline on iOS + Android. `Traveler` wants a trustworthy itinerary from `saving` to `comfort`, with real `Place` data and `Review` evidence, without asking the AI to invent facts.

## Solution

Build **TravelApp**: a Flutter iOS + Android app backed by a Rust service. `Traveler` chooses a `Destination` in Vietnam, number of days, `BudgetMode` (`saving` or `comfort`), and preferences. `/api/itineraries/generate` reads only pre-indexed, cleaned `Place` + `ReviewChunk` data from PostgreSQL + PostGIS, asks the LLM only to select and order existing `place_id`s, then Rust validates output and recomputes `est_cost` totals before returning a structured `Itinerary`. `saving` and `comfort` itineraries must differ materially. The Flutter client shows a day-by-day `Itinerary`, estimated costs, `Place`s on a map in order, attached `Review` evidence/links, `BudgetMode`, and offline saved snapshots. Social/video ingestion, deduplication, and embedding run separately in a background worker from permitted sources/APIs, never block `/api/itineraries/generate`, never scrape in violation of ToS, and keep source link + attribution. Vietnam-wide schema and ingestion are supported; ship MVP as one vertical slice `Destination` then expand. pgvector and Redis are deferred until measured need; no default extra stores.

## User Stories

1. As a `Traveler`, I want to choose any `Destination` in Vietnam, so that my `Itinerary` starts from where I want to go.
2. As a `Traveler`, I want Vietnam-wide data support, so that the app is not limited to one region in the long run.
3. As a `Traveler`, I want the first working app slice to be shippable for one `Destination`, so that I can use it before full Vietnam coverage is complete.
4. As a `Traveler`, I want to enter number of days, so that my `Itinerary` matches my trip length.
5. As a `Traveler`, I want to choose `BudgetMode=saving`, so that I minimize costs for eating, lodging, tickets, and movement.
6. As a `Traveler`, I want to choose `BudgetMode=comfort`, so that I get comfort, rest, convenience, and quality experiences, not just lower numbers.
7. As a `Traveler`, I want `saving` and `comfort` itineraries to differ materially, so that the choice means something real.
8. As a `Traveler`, I want to add preferences such as good food, less travel distance, nice views, rest, lodging quality, or total comfort, so that my `Itinerary` reflects my taste.
9. As a `Traveler`, I want preferences separate from `BudgetMode`, so that budget and taste are independent controls.
10. As a `Traveler`, I want a day-by-day `Itinerary`, so that I know what to do each day.
11. As a `Traveler`, I want time slots for each `Place`, so that my day is usable.
12. As a `Traveler`, I want ordered `Place`s per day, so that I can move efficiently.
13. As a `Traveler`, I want nearby `Place`s grouped together, so that I don't travel too far within a session.
14. As a `Traveler`, I want estimated average duration for each `Place`, so that my schedule is realistic.
15. As a `Traveler`, I want known `Place` types such as eating, sightseeing, lodging, or cafe, so that I can understand each stop.
16. As a `Traveler`, I want `Place` to be a concrete venue/POI, not vague "địa điểm", so that I can actually go there.
17. As a `Traveler`, I want `Destination` and `Place` kept separate, so that choosing a province/city is not confused with choosing a venue.
18. As a `Traveler`, I want coordinates for each `Place`, so that the map is accurate.
19. As a `Traveler`, I want coordinates to come from trusted DB records, so that the AI cannot invent locations.
20. As a `Traveler`, I want map markers numbered in time order per day, so that I can follow the route.
21. As a `Traveler`, I want route lines between `Place`s in a day, so that movement is clear.
22. As a `Traveler`, I want a `Place`'s `BudgetTier` (`saving`, `moderate`, `comfort`) and price range, so that I understand its price class.
23. As a `Traveler`, I want `BudgetTier` of a `Place` not conflated with my `BudgetMode`, so that I can pick comfort on a saving budget or vice versa intentionally.
24. As a `Traveler`, I want per-item `est_cost`, total estimated cost, and currency, so that budgeting is transparent.
25. As a `Traveler`, I want `est_cost` for eating/food, tickets, movement, and lodging, so that totals are not hidden.
26. As a `Traveler`, I want totals recomputed by the Rust server before display, so that I can trust the math.
27. As a `Traveler`, I want `saving` mode to prioritize cheap food, lodging, tickets, compact movement, and viable `saving`/`moderate` `Place`s.
28. As a `Traveler`, I want `comfort` mode to prioritize comfort, convenience, rest, quality, comfortable lodging/movement, and better experiences.
29. As a `Traveler`, I want no invented `Place` names, coordinates, or prices, so that my `Itinerary` is grounded.
30. As a `Traveler`, I want the AI to choose and order only `place_id`s already in the DB, so that every stop is verifiable.
31. As a `Traveler`, I want a `Review` attached to a `Place`, so that I can see why it is recommended.
32. As a `Traveler`, I want `Review` to include highlighted food, cost tips, experience, and source link, so that evidence is useful.
33. As a `Traveler`, I want `ReviewChunk`s cleaned and deduplicated, so that repeated or noisy content does not distort recommendations.
34. As a `Traveler`, I want source link + attribution retained, so that I can check the original video/post.
35. As a `Traveler`, I want relevant `Review` evidence attached to each `Place`, so that recommendations are transparent.
36. As a `Traveler`, I want video `Review`s to display well without blocking itinerary text, so that my app is fast on weak connections.
37. As a `Traveler`, I want video lists to render smoothly, so that scrolling a `Place` doesn't lag or crash memory.
38. As a `Traveler`, I want video/social evidence to need network, so that I understand offline limits.
39. As a `Traveler`, I want no ToS-violating scraping, so that ingestion is legitimate.
40. As a `Traveler`, I want ingestion not to block my request, so that itinerary generation stays responsive.
41. As a `Traveler`, I want `/api/itineraries/generate` to read pre-indexed `Place`/`ReviewChunk` data, so that `Review` processing doesn't slow me down.
42. As a `Traveler`, I want social/video ingestion in a separate background worker, so that `/api/itineraries/generate` stays fast.
43. As a `Traveler`, I want my generated `Itinerary` saved, so that I can reopen it later.
44. As a `Traveler`, I want a snapshot saved, so that I don't need to regenerate or call AI again.
45. As a `Traveler`, I want offline saved `Itinerary`, so that I can read my plan in weak-signal areas.
46. As a `Traveler`, I want offline scope limited to saved/generated `Itinerary`, so that I don't expect video/social/map data to work offline.
47. As a `Traveler`, I want a one-codebase Flutter app for iOS + Android, so that behavior is consistent.
48. As a `Traveler`, I want quick input, a `BudgetMode` slider/button from tiết kiệm→thoải mái, preference tags, and progress feedback, so that generation feels clear.
49. As a `Traveler`, I want progress labels while loading, so that I know what is happening.
50. As a `Traveler`, I want skeleton loading, so that waiting feels stable.
51. As a `Traveler`, I want cheap structured-output LLM generation, so that `Itinerary` is valid.
52. As a `Traveler`, I want no PII sent to the LLM provider unnecessarily, so that my data is protected.
53. As a `Traveler`, I want similar requests to reuse normalized cached `Itinerary` templates when safe, so that generation is faster.
54. As a `Traveler`, I want no user-sensitive cached data, so that private data is not leaked.
55. As a `Traveler`, I want pgvector and Redis not added by default, so that complexity isn't added before measured need.
56. As a `Traveler`, I want no raw scrape fallback, so that ingestion respects platform rules.
57. As a `Traveler`, I want output payloads to include only fields needed for UI, so that apps are fast.
58. As a `Traveler`, I want paginated feeds for `Review`/`Place`, so that lists don't overload memory.
59. As a `Traveler`, I want stable API contract between Flutter and Rust serde types, so that client and server don't drift.
60. As a `Traveler`, I want Rust server validation and recomputation, so that LLM output can't create invalid itineraries.
61. As a `Traveler`, I want account sync not required for MVP, so that saved `Itinerary` can stay local.
62. As a `Traveler`, I want saved `Itinerary`s to work on iOS + Android, so that my data is portable within the app.
63. As a `Traveler`, I want Vietnam destination naming and domain vocabulary consistent, so that I don't confuse terms.
64. As a `Traveler`, I want source-quality limitations clear, so that I don't assume every `Place`/`Review` is perfect.
65. As a `Traveler`, I want `est_cost` labeled as estimate, not guaranteed price, so that I don't overtrust budget totals.
66. As a `Traveler`, I want external provider uncertainty not hidden, so that I can decide whether to verify before going.
67. As a `Traveler`, I want no "auto search everywhere in realtime" assumption, so that trusted pre-indexed data is used instead.
68. As a `Traveler`, I want source `Review` links when network available, so that I can inspect evidence.
69. As a `Traveler`, I want no invented `Review`, so that recommendations stay honest.
70. As a `Traveler`, I want my preferences and `BudgetMode` to affect ordering, filtering, and materially different outputs, so that the app responds to my needs.

## Implementation Decisions

- **Domain model:** use `Traveler`, `Destination`, `Place`, `Review`, `ReviewChunk`, `BudgetMode`, `BudgetTier`, `Itinerary`. Avoid glossary-forbidden synonyms: POI/spot/venue/địa điểm for `Place`; location/region/điểm đến for `Destination`; schedule/trip plan/route for `Itinerary`; raw social post/video/embedding for `ReviewChunk`.
- **Budget:** `BudgetMode` = `saving|comfort`; `BudgetTier` = `saving|moderate|comfort`; don't conflate. `BudgetMode` is `Traveler`'s choice; `BudgetTier` classifies a `Place`. `est_cost` per item + total + currency. `saving` vs `comfort` must differ materially.
- **Architecture:** **Flutter (Dart)** one codebase iOS + Android. **Rust backend**; serde types are API contract. **PostgreSQL + PostGIS** for `Place` geo queries, radius filtering, clustering; indexes for filters; SELECT only needed columns; connection pooling. No pgvector/Redis by default; add only after measured need. No other stores by default.
- **Core API:** expose `POST /api/itineraries/generate`. Request carries `Destination`, `days`, `BudgetMode`, `preferences`. Response is normalized `Itinerary`. API contract is stable Rust↔Flutter. Payloads compact; paginate feeds. `/generate` reads only pre-indexed `Place`/`ReviewChunk`.
- **Generate flow:** validate request → optionally reuse short-TTL normalized cache/template → filter `Place`s in PostgreSQL+PostGIS by `Destination`, type, `BudgetTier`, `BudgetMode`, preferences, location clustering → retrieve relevant `ReviewChunk`s → call LLM with fixed JSON Schema/Structured Output → LLM only selects/orders existing `place_id`s + toạ độ from DB → Rust `serde` validates → recompute/verify `est_cost` totals → persist snapshot → return grounded `Itinerary`.
- **AI guardrail:** LLM never invents `Place` names, coordinates, `place_id`s, `Review`, source, or prices. Unknown facts are omitted or clearly marked unverified; no fake precision. No PII sent unnecessarily. No per-user sensitive cache. No provider PII sharing beyond need.
- **Itinerary output:** day-by-day, time slots, ordered `Place`, `place_id`, known `Destination`, type, lat/lng, `est_cost`, per-item + total cost, `BudgetTier`, `BudgetMode`, `Review` summary, source link + attribution, `avg_duration_mins`, notes; snapshot for reopening offline. Map markers in order + route lines. Review evidence visible.
- **Ingestion:** separate background worker; periodic/cron refresh; permitted sources/APIs only; no realtime scrape in core; no ToS violation; source link + attribution. Clean text, dedup `Place`/links, normalize `Destination`, classify `Place`, classify `BudgetTier`, extract cost/food tips, embeddings only if pgvector later, update pre-indexed `Place`/`ReviewChunk`. Worker never blocks `/api/itineraries/generate`.
- **LLM:** cheap structured-output model; JSON Schema; validate/retry; output only needed fields; no unnecessary PII; safe fallback to non-AI ordering/filtering; `saving` vs `comfort` prompts/filters differ materially. No unverified provider/pricing baked in.
- **Offline + map + video:** local saved `Itinerary` snapshot offline; basic offline saved-itinerary; map provider chosen later; TikTok/video/social links need network; smooth vertical video lists; only active video rendered; paging/lazy loading; Flutter/RN choice moot (Flutter); no account sync MVP.
- **Repo status:** pre-code; no build/lint/test commands yet; add commands once Flutter + Rust scaffolded. Ship product first; hard-coded Rust not forced if it blocks shipping. No source-code artifacts in this spec; no specific file paths/code snippets; no prototype snippet used.

## Testing Decisions

- **Good tests:** test external behavior only, not implementation details. Verify user-visible `Itinerary` correctness, domain invariants, API contract, `BudgetMode` difference, grounding, no hallucination, cost recomputation, ordering/geo clustering, `Review` evidence, offline saved snapshot, ingestion output, not internal call sequences.
- **Seam proposal:** one highest core seam at Rust HTTP API `POST /api/itineraries/generate`: seed DB `Place`/`ReviewChunk`, call API, assert response schema, `place_id`s only from DB, no invented fields, `BudgetMode` material difference, `est_cost` recompute, no PII, no realtime ingestion. `User dismissed seam confirmation; using recommended seam; revise tracker if wrong.`
- **Subordinate seams not replacing core seam:** Flutter `Itinerary` screen seam with mocked Rust API; background ingestion worker seam with permitted source fixtures + assert cleaned/dedup output + no core blocking; Flutter saved-offline `Itinerary` seam.
- **Modules to test:** Rust API + `Itinerary` domain/validation/cost; PostGIS filtering/ordering/clustering; LLM output validation/fallback; saved snapshots; ingestion normalization/dedup; Flutter screens/state; offline saved `Itinerary`; map/video rendering; no PII/provider leakage.
- **Prior art:** no existing tests; pre-code; no build/lint/test commands yet. No existing seams; highest seam proposed. Use no testing framework decision yet; add after scaffolding. Rust + Flutter tests added once commands exist. No implementation-specific test details.
- **Pending research before building providers/ingestion:** TikTok/MXH ToS + official APIs + attribution; map provider; LLM provider + pricing + PII; Vietnam dataset quality; source legality. Research facts feed this spec/tickets; don't bake unverified provider claims into tests.

## Out of Scope

- Building code now; `/to-spec` only creates spec. `/to-tickets` later splits. No `/implement`.
- Realtime scraping in core `/api/itineraries/generate`; no raw scrape; no ToS-violating ingestion; no fake source; no invented `Review`.
- AI inventing `Place` names, coordinates, `place_id`s, `Review`, or prices; no unverified `est_cost`; no guaranteed price claims.
- pgvector/Redis by default; extra stores; account sync; user auth unless later decided; PII sharing; per-user sensitive cache; offline video/map/social guarantee.
- `/triage` on already-created tickets; `/wayfinder` unless fog reopens; `/wayfinder` straight to `/implement`; graphify rebuild for empty repo unless needed.
- Specific file paths or code snippets; no prototype snippet included. No build/lint/test commands yet; add once scaffolded.
- Confirming seams: user dismissed check; proposed seam recorded; not claimed user-approved.
- Anything contradicting ADR-0001 Flutter, ADR-0002 pre-indexed offline ingestion/no scrape + attribution, ADR-0003 PostgreSQL+PostGIS + deferred pgvector/Redis, ADR-0004 budget model + AI `place_id` + server validation/recompute; any contradiction must be surfaced, not silently overridden.

## Further Notes

- **Language:** code/docs use `GLOSSARY.md`; no `_Avoid_` synonyms; no glossary implementation details; no `BudgetMode`/`BudgetTier` conflation.
- **ADRs:** ADR-0001 Flutter iOS+Android; ADR-0002 pre-indexed social/video review ingestion not realtime scraping core + permitted sources + attribution; ADR-0003 PostgreSQL+PostGIS + deferred pgvector/Redis; ADR-0004 budget model + AI constrained to `place_id` + server validation/recompute + materially different `saving`/`comfort`.
- **Tracker:** local markdown `.scratch/self-guided-vietnam-travel/spec.md`; tickets later one per file under `.scratch/self-guided-vietnam-travel/issues/<NN>-<slug>.md`, numbered `01`, `Status`, `Blocked by`; comments under `## Comments`. `ready-for-agent`, no extra triage. `/setup-matt-pocock-skills` not needed; tracker + triage + domain docs already provided.
- **Next:** `/to-tickets` then `/implement` per ticket + `/tdd` + `/code-review`, or `/implement-spec`; `/pr`; `/retro`. Keep `/grill-with-docs` → `/to-spec` → `/to-tickets` same context until after `/to-tickets`; don't loop map to `/implement`. `/research` pending facts; `/wayfinder` not needed unless fog returns.
- **Seam note:** seam check attempted; user dismissed; recommended seam used; not user-confirmed. `Testing Decisions` records seam for editing.

## Sau review 2026-12-02

Tickets 01–11 đã merge vào `main`. Review đối chiếu code thật thấy lệch so với spec; phần sửa nằm trong [review-fixes/spec.md](../review-fixes/spec.md):

- US 29/69 (không bịa `Place`/`Review`): `Review` seed tự viết, link TikTok/YouTube và handle giả, nhiều chỗ lưu trú bịa tên. Seed thành dữ liệu mẫu chỉ dùng khi dev.
- US 7/27/28: `saving` vs `comfort` chỉ khác nhờ chấm điểm + dữ liệu seed; LLM path không kiểm. Chỗ ở chuyển sang lọc cứng (ADR-0004 sửa đổi).
- US 24–26: chuyến N ngày tính N đêm lưu trú; ăn/vé theo đầu người nhưng không có số người.
- US 11/14: khung giờ cố định, không có giờ cụ thể, `avg_duration_mins` không ảnh hưởng lịch; `Place` lặp giữa các ngày khi `Destination` ít `Place`.
- US 20/21: bản đồ chỉ là lưới vẽ tay, không có nền bản đồ.
- LLM: không có key thì luôn chạy thuật toán dự phòng; nay thuật toán là đường chính (ADR-0004 sửa đổi).
- Ingestion: chỉ chạy với fixture; connector YouTube luôn dùng toạ độ Đà Lạt.
- Chữ UI lẫn thuật ngữ dev ("Tier: saving", "Place DB"...), do regex glossary chặn "địa điểm"/"điểm đến".
