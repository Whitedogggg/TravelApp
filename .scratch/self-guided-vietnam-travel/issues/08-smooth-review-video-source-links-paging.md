# 08: Smooth `Review` video + source links + paging

**What to build:** vertical `Review` video list doesn't block `Itinerary`, only active video rendered, lazy loading/paging, network-needed state, source link + attribution, no offline video guarantee, Flutter + tests.

**Blocked by:** 04 `Review` + `ReviewChunk` evidence + source/attribution

**Status:** done

- [x] video `Review`s display well; doesn't block `Itinerary` text; smooth vertical list; only active video rendered; lazy loading/paging; memory-safe; network-needed state; source link + attribution; no offline video guarantee; Flutter + tests.

## Comments

- **2026-11-30**: Implemented Ticket 08 via TDD across backend and Flutter:
  - Added `GET /api/places/{place_id}/reviews?offset=0&limit=5` (`backend/src/reviews_api.rs`) returning paginated `PlaceReviewsPage` (`requires_network: true`, `has_more`, `total_count`, clamped `limit` `1..=20`, stable ordering) from PostgreSQL `reviews` + `review_chunks`, with integration tests in `backend/tests/reviews_paging_test.rs`.
  - Added `PlaceReviewsApiClient` in `app/lib/services/itinerary_api_client.dart` (implemented by `HttpItineraryApiClient`), `PlaceReviewsPage` / `ReviewFeedItem` in `app/lib/models/review_feed.dart`, `ReviewVideoSurfaceController` (`VideoPlayerSurfaceController` backed by `video_player`) in `app/lib/services/review_video_controller.dart`, and `ReviewVideoFeed` (`PageView.builder` vertical feed with active-only video controller lifecycle, lazy prefetching, network-needed error/retry state, no-offline-video disclaimer, and copyable source links + attribution) in `app/lib/widgets/review_video_feed.dart`.
  - Wired on-demand `'Xem Video Review'` navigation in `app/lib/screens/itinerary_planner_screen.dart` so `Itinerary` text renders immediately without blocking; verified with `app/test/review_video_feed_test.dart`, `flutter analyze`, `flutter test`, `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`, and `GLOSSARY.md` `_Avoid_` scan.
