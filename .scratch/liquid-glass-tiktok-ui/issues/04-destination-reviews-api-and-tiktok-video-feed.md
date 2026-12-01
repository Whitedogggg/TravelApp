# 04: `Destination`-wide `Review` paging API (`GET /api/destinations/{destination_id}/reviews`) & TikTok-style `Video` feed

**What to build:** Full vertical slice across Rust and Flutter: Rust exposes paginated `GET /api/destinations/{destination_id}/reviews` returning grounded `Review` items across the `Destination` with compact `Place` metadata (`place_id`, `place_name`, `place_type`, `budget_tier`, `est_cost`, `lat`, `lng`), excluding chunkless orphan rows; Flutter upgrades the `Video` tab into a full-screen TikTok-style vertical `PageView` across the active `Destination` (with optional single-`Place` filter mode when opened from `Itinerary`/`Khám phá`), active-only video controller lifecycle, tap play/pause + mute + thin bottom progress bar when `video_stream_url` is present, full-screen Rich Story Card when only a webpage `source_url` exists, frosted glass `Review` detail bottom sheet, copyable `source_url` + `attribution`, and explicit network-needed error/retry state.

**Blocked by:** 01 Liquid Glass + Aurora/Night theme primitives, `lottie` motion tokens & 5-tab stateful shell

**Status:** ready-for-agent

- [ ] Rust `GET /api/destinations/{destination_id}/reviews?offset=...&limit=...` clamps `limit`, excludes chunkless orphan `reviews` rows, returns grounded `Place` metadata + `requires_network: true` + honest `verification_status`, and returns `404` on unknown `Destination`.
- [ ] `Video` tab streams `Review` items continuously across the active `Destination` with lazy paging (`hasMore`) and supports optional single-`Place` filter mode with a clear reset-to-`Destination` chip.
- [ ] Only the active page index initializes a video controller (immediately disposing inactive controllers), supporting tap play/pause, mute toggle, and a thin progress bar when `video_stream_url` is present.
- [ ] Items with webpage-only `source_url` (`video_stream_url == null`) render a full-screen Rich Story Card without feeding HTML URLs to `VideoPlayerController` or violating platform ToS.
- [ ] Frosted glass `Review` detail bottom sheet displays `highlighted_foods`, `cost_tips`, `experience_notes`, `Chưa kiểm chứng` badge, and copyable source/attribution, plus clear network-needed state offline.
- [ ] Rust HTTP seam tests and Flutter `TravelApp`/feed seam tests verify `Destination` paging, active-only disposal, stream vs Rich Story Card branching, and offline network-needed behavior.

## Comments
