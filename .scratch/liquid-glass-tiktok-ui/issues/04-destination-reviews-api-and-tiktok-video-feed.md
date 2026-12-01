# 04: `Destination`-wide `Review` paging API (`GET /api/destinations/{destination_id}/reviews`) & TikTok-style `Video` feed

**What to build:** Full vertical slice across Rust and Flutter: Rust exposes paginated `GET /api/destinations/{destination_id}/reviews` returning grounded `Review` items across the `Destination` with compact `Place` metadata (`place_id`, `place_name`, `place_type`, `budget_tier`, `est_cost`, `lat`, `lng`), excluding chunkless orphan rows; Flutter upgrades the `Video` tab into a full-screen TikTok-style vertical `PageView` across the active `Destination` (with optional single-`Place` filter mode when opened from `Itinerary`/`Khám phá`), active-only video controller lifecycle, tap play/pause + mute + thin bottom progress bar when `video_stream_url` is present, full-screen Rich Story Card when only a webpage `source_url` exists, frosted glass `Review` detail bottom sheet, copyable `source_url` + `attribution`, and explicit network-needed error/retry state.

**Blocked by:** 01 Liquid Glass + Aurora/Night theme primitives, `lottie` motion tokens & 5-tab stateful shell

**Status:** done

- [x] Rust `GET /api/destinations/{destination_id}/reviews?offset=...&limit=...` clamps `limit`, excludes chunkless orphan `reviews` rows, returns grounded `Place` metadata + `requires_network: true` + honest `verification_status`, and returns `404` on unknown `Destination`.
- [x] `Video` tab streams `Review` items continuously across the active `Destination` with lazy paging (`hasMore`) and supports optional single-`Place` filter mode with a clear reset-to-`Destination` chip.
- [x] Only the active page index initializes a video controller (immediately disposing inactive controllers), supporting tap play/pause, mute toggle, and a thin progress bar when `video_stream_url` is present.
- [x] Items with webpage-only `source_url` (`video_stream_url == null`) render a full-screen Rich Story Card without feeding HTML URLs to `VideoPlayerController` or violating platform ToS.
- [x] Frosted glass `Review` detail bottom sheet displays `highlighted_foods`, `cost_tips`, `experience_notes`, `Chưa kiểm chứng` badge, and copyable source/attribution, plus clear network-needed state offline.
- [x] Rust HTTP seam tests and Flutter `TravelApp`/feed seam tests verify `Destination` paging, active-only disposal, stream vs Rich Story Card branching, and offline network-needed behavior.

## Comments

- **2026-12-01:** Implemented Ticket 04 (`Destination`-wide `Review` paging API & TikTok-style `Video` feed).
  - Added `GET /api/destinations/{destination_id}/reviews` in [`backend/src/reviews_api.rs`](backend/src/reviews_api.rs) and [`backend/src/lib.rs`](backend/src/lib.rs) returning grounded `Place` metadata (`place_id`, `place_name`, `place_type`, `budget_tier`, `est_cost`, `lat`, `lng`), `experience_notes`, `requires_network: true`, honest `verification_status`, limit clamping, `404` on unknown `Destination`, and chunkless orphan exclusion.
  - Added `DestinationReviewsPage` and `PlaceReviewsApiClient.fetchDestinationReviews` in [`app/lib/models/review_feed.dart`](app/lib/models/review_feed.dart) and [`app/lib/services/itinerary_api_client.dart`](app/lib/services/itinerary_api_client.dart), plus `isMuted` / `progress` / `setMuted` / `toggleMute` in [`app/lib/services/review_video_controller.dart`](app/lib/services/review_video_controller.dart).
  - Upgraded [`app/lib/widgets/review_video_feed.dart`](app/lib/widgets/review_video_feed.dart), [`app/lib/screens/travel_shell.dart`](app/lib/screens/travel_shell.dart), and [`app/lib/screens/itinerary_planner_screen.dart`](app/lib/screens/itinerary_planner_screen.dart) into a full-screen TikTok vertical `PageView` across the active `Destination` with optional single-`Place` filter + reset-to-`Destination` chip, active-only controller lifecycle, tap play/pause + mute + thin bottom progress bar, full-screen Rich Story Card for webpage-only URLs, frosted glass `Review` detail bottom sheet, copyable source + attribution, and explicit network-needed error/retry states.
  - Verified with full `tool\smoke.ps1` (`flutter analyze`, `flutter test`, `flutter build apk --debug`, `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`, `--smoke-check`) and parallel `/code-review` (Standards + Spec).
