# Primary-Source Research: LLM Provider, Permitted Ingestion Sources & Flutter Packages

Research date: `2026-11-30` (for Tickets `05`, `06`, `07`, `08`, `09`).
All claims are drawn from official provider documentation and `pub.dev` pages, without unverified pricing or ToS assumptions.

---

## 1. Ticket 06 — Cheap Structured-Output LLM Provider & No-PII Policy

### Comparison Summary

| Provider / Model | Native JSON Schema Structured Output | Published API Pricing (per 1M tokens) | Default API Privacy / Training / Retention |
| :--- | :--- | :--- | :--- |
| **OpenAI `gpt-4.1-nano`** *(Primary recommended default)* | Yes (`response_format: { type: "json_schema", strict: true }`, no extra schema fee) | Input `$0.10` (Cached `$0.025`), Output `$0.40`, Context `1M` | API traffic **not** used for model training by default; abuse-monitoring retention up to 30 days unless Zero Data Retention (ZDR) is approved |
| **OpenAI `gpt-4o-mini`** | Yes (`response_format` with `json_schema`, `strict: true`) | Input `$0.15` (Cached `$0.075`), Output `$0.60`, Context `128K` | Same OpenAI API default no-training + 30-day abuse log policy |
| **OpenAI `gpt-4.1-mini`** | Yes (`json_schema`, `strict: true`) | Input `$0.40`, Output `$1.60`, Context `1M` | Same OpenAI API default no-training + 30-day abuse log policy |
| **Google `gemini-2.5-flash-lite`** *(Secondary/env-selectable option)* | Yes (`response_mime_type: "application/json"`, `response_json_schema`) | Paid tier: Input `$0.10` (text/image/video), Output `$0.40` (includes thinking tokens) | **Paid Tier only**: not used for model training; limited abuse logs (ZDR requires Vertex AI DPA). **Free Tier is NOT suitable** (prompts/outputs may be used for product improvement/review) |
| **Google `gemini-2.5-flash`** | Yes (`response_json_schema`) | Paid tier: Input `$0.30`, Output `$2.50` | Paid Tier same as above |
| **Anthropic Claude Haiku 4.5** | Yes (`output_config.format` `json_schema` / `strict: true`) | Input `$1.00`, Output `$5.00` (Prompt caching writes `$1.25` / reads `$0.10`) | Commercial API data not used for model training by default; never put sensitive data inside JSON Schema field names/enums because schemas are cached separately |

### Architectural Recommendation for Ticket 06
1. **Default provider abstraction (`LlmPlannerClient` trait in Rust)**:
   - Implement a provider-agnostic async trait in `backend` with a **deterministic non-AI fallback** (always active when no API key is configured, on network/provider timeout, HTTP 429/5xx, or `serde`/grounding validation failure after retry).
   - Default OpenAI-compatible HTTP client targeting **`gpt-4.1-nano`** (`OPENAI_API_KEY`, configurable `LLM_MODEL` / `LLM_BASE_URL` / `LLM_TIMEOUT_MS`) using strict `json_schema` (`strict: true`), and optional **`gemini-2.5-flash-lite`** paid-tier adapter (`GEMINI_API_KEY`, only when explicitly configured on paid billing).
2. **Hard Privacy & Grounding Guardrails**:
   - **Zero PII in prompts or JSON Schema**: Send only `destination_id`, `days`, `budget_mode`, normalized `preferences`, and pre-indexed `Place` candidates (`place_id`, `name`, `place_type`, `budget_tier`, `est_cost`, `avg_duration_mins`, `lat`, `lng`, `tags`, brief cleaned `ReviewChunk` tips). Reject/strip any unexpected user identifier, email, phone number, device ID, or free-text PII before building the LLM prompt.
   - **No per-user sensitive cache**: Never key any normalized template cache on user identity or raw free-text; only cache normalized `(destination_id, days, budget_mode, sorted_preferences)` if needed, and keep it optional/safe.
   - **Constrained output**: LLM JSON Schema returns only ordered days with `time_slot` and `place_id` selections from the supplied candidate list. Rust deserializes with `serde`, rejects any unknown/duplicate `place_id`, retries once if malformed, falls back safely to deterministic scoring if still invalid, and **always hydrates all `Place` fields, coordinates, `Review` summaries, and recomputed `est_cost` totals from PostgreSQL**.

Primary sources checked:
- OpenAI API Pricing & Structured Outputs & Data Privacy docs (`openai.com` / `platform.openai.com`)
- Google Gemini API Pricing, Structured Outputs & Paid vs Free Terms (`ai.google.dev/gemini-api/docs`)
- Anthropic Claude Platform Pricing, Structured Outputs & Data Retention docs (`platform.claude.com` / `anthropic.com`)

---

## 2. Ticket 09 — Permitted Ingestion Sources & ToS Compliance

| Source | Official Access Mechanism | What Is Permitted vs Prohibited | Attribution & Caching Rules |
| :--- | :--- | :--- | :--- |
| **YouTube Data API v3** *(Primary permitted video `Review` source)* | Official REST API (`search.list` = 100 quota units/call, `videos.list` = 1 unit/call; default 10,000 units/day) | Permitted for authorized public video metadata, titles, descriptions, and captions/links via API key / OAuth. **No HTML/page scraping** | Keep canonical video `source_url` + creator/channel `attribution`; refresh or expire cached API metadata per YouTube API Services Developer Policies (avoid indefinite stale storage without refresh) |
| **TikTok Display API / Research API / oEmbed** | OAuth `Display API` (`/v2/user/info/`, `/v2/video/list/`), `oEmbed`, `Research API` | **Display API** only accesses an OAuth-authenticated creator's own opted-in videos (useful for creator-submitted `Review`s). **Research API** is strictly non-commercial / academic only. **Public scraping of TikTok is prohibited** | Retain original TikTok video URL + `@handle (TikTok)` attribution; honor user revocation/disconnect |
| **OpenStreetMap (Overpass API & Nominatim)** | Public Overpass (`overpass-api.de`) & Nominatim (`nominatim.openstreetmap.org`) | Permitted for lightweight/curated `Place` coordinate verification with custom `User-Agent`. **Nominatim**: max 1 req/sec, no bulk automated geocoding. **Overpass**: light automated usage only (<10 MB/day or self-host/commercial mirror for scale) | Mandatory ODbL attribution (`© OpenStreetMap contributors` + `https://www.openstreetmap.org/copyright`); cache locally to minimize hits |
| **Permitted Curated JSON/Feed Connector** | Local/partner permitted JSON feed adapter implementing the ingestion `SourceConnector` trait | Ideal deterministic source for offline worker tests and curated Vietnam datasets without violating any platform ToS | Store `source_url`, `attribution`, `content_hash`, and `is_verified` flag (`TRUE` only for real verified ingestion, `FALSE` for synthetic seed fixtures) |

### Architectural Recommendation for Ticket 09
- Build a **separate Rust binary** (`backend/src/bin/ingestion_worker.rs`) backed by a dedicated module (`backend/src/ingestion.rs`) and `PermittedSourceConnector` trait (with YouTube Data API v3 HTTP connector + OSM/curated JSON feed connector + OAuth-scoped TikTok Display/oEmbed connector; **zero raw HTML/DOM scraping**).
- Run periodic/one-shot refresh (`--once` or interval loop) completely outside `/api/itineraries/generate` so core API latency is never blocked.
- Normalize `Destination`, classify `PlaceType` + `BudgetTier`, extract `highlight_food` / `cost_tip` / `experience_note`, clean text, deduplicate `Place` and `ReviewChunk` by `(place_id, content_hash)` and canonical `source_url`, retain `source_url` + `attribution`, and upsert into `destinations`, `places`, `reviews`, `review_chunks`.

Primary sources checked:
- Google Developers YouTube Data API v3 Quota & Developer Policies (`developers.google.com`)
- TikTok for Developers Display API, Research API, and oEmbed Terms (`developers.tiktok.com`)
- OpenStreetMap Foundation Nominatim & Overpass Usage Policies (`osmfoundation.org`, `wiki.openstreetmap.org`)

---

## 3. Flutter Packages Compatibility (`app/pubspec.yaml`, Dart SDK `^3.14.0`)

Verified on `pub.dev` (all Dart 3 compatible):
- **`shared_preferences` (`^2.5.5`)** / **`path_provider` (`^2.1.5`)**: Persistent local snapshot storage on iOS + Android for Ticket `07` (with an abstract `ItinerarySnapshotStore` interface so widget tests run deterministically in-memory without platform channels, and production wires `SharedPreferences` or file storage).
- **`flutter_map` (`^8.3.2`) + `latlong2`** OR **pure-Flutter interactive `CustomPainter` route canvas**:
  - Note for Ticket `05`: A pure-Flutter interactive vector route map (`CustomPainter` + zoom/pan `InteractiveViewer` + numbered markers in order + day route polylines using DB `lat`/`lng`) works **100% offline in widget tests and APK builds without requiring external tile network access or tile API keys**, while keeping coordinates strictly grounded in DB `lat`/`lng`. If OSM tiles are later added (`flutter_map`), ODbL attribution (`© OpenStreetMap contributors`) must be displayed.
- **`video_player` (`^2.14.0`)**: Official Flutter plugin for inline active-only video playback on iOS + Android for Ticket `08` (wrapped behind a testable player controller interface so widget tests verify active-only instantiation, disposal on scroll/page change, lazy paging, and network-required fallback cleanly).
