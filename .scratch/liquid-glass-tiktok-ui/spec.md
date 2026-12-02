# Liquid Glass + Glassmorphism + Motion UI & TikTok-Style Review Feed

**Status:** done
**Type:** spec

## Problem Statement

`Traveler` currently interacts with TravelApp through a single scrollable planner screen where the route map, `Destination`/`Place` browser, saved offline snapshots, and `Review` video feed live behind secondary buttons or modals. That layout hides core travel discovery behind extra taps, lacks a cohesive visual identity and physical motion feedback, and limits the `Video` feed to a single `Place` (often stopping after 1 item instead of letting `Traveler` browse a `Destination` smoothly). `Traveler` wants a unified 5-tab mobile interface combining Liquid Glass navigation controls, Glassmorphism content cards, purposeful motion + Lottie states, and a TikTok-style vertical `Video` experience — without compromising grounded `Place` data, honest verification badges, ToS compliance, or offline reliability.

## Solution

Upgrade TravelApp's Flutter client into a 5-tab stateful shell anchored by a floating **Liquid Glass Capsule** bottom menu bar (`Trang chủ`, `Bản đồ`, `Video`, `Khám phá`, `Đã lưu`) over an **Aurora Mist** light gradient (automatically adapting to **Night Obsidian** dark mode). Apply **Liquid Glass** (frosted blur, specular rim highlight, subtle sheen, interactive press scale, and morphing active tab capsule) to floating navigation, headers, CTAs, and overlay action rails, while keeping content cards cleanly legible with **Glassmorphism** and `RepaintBoundary` isolation. Follow `motion-design-skill` timing and directional curves alongside self-contained Lottie animations (`loading`, `saved_offline`, `empty`) and strict `reduced-motion` support. Extend the Rust backend with a paginated `Destination`-wide `Review` feed endpoint so the `Video` tab lets `Traveler` vertically scroll across pre-indexed `Place` `Review`s in the active `Destination` with TikTok-style controls (double-tap heart/local favorite `Place`, jump to `Bản đồ`, frosted `Review` detail sheet, origin link sharing/opening, play/pause/mute/progress when a direct `video_stream_url` exists, and a full-screen Rich Story Card when only a webpage URL is available).

## User Stories

1. As a `Traveler`, I want a floating Liquid Glass bottom menu bar with 5 tabs (`Trang chủ`, `Bản đồ`, `Video`, `Khám phá`, `Đã lưu`), so that I can jump to any core feature in one tap.
2. As a `Traveler`, I want a morphing capsule indicator and smooth directional motion when switching tabs, so that navigation feels responsive and physically grounded.
3. As a `Traveler`, I want tab state preserved when moving between `Trang chủ`, `Bản đồ`, `Video`, `Khám phá`, and `Đã lưu`, so that my generated `Itinerary`, filters, and scroll position are not lost.
4. As a `Traveler`, I want an `Aurora Mist` light Glassmorphism + Liquid Glass theme by default, so that cards, prices, and route details remain crisp outdoors in daylight (`>= 4.5:1` contrast).
5. As a `Traveler`, I want the interface to adapt automatically to `Night Obsidian` dark glass when my device uses Dark Mode, so that viewing `Video` and maps at night is comfortable.
6. As a `Traveler`, I want animations to honor system reduced-motion settings, so that motion sensitivity never blocks app usability.
7. As a `Traveler`, I want purposeful micro-interactions, staggered card entrances (`< 500ms`), and Lottie animations for loading, saved-offline confirmation, and empty states, so that waiting and state transitions feel polished.
8. As a `Traveler`, I want opening the `Bản đồ` tab directly to show my active `Itinerary` route — or the selected `Destination`'s `Place`s with a quick action to generate an `Itinerary` — so that the map tab is always useful.
9. As a `Traveler`, I want opening the `Khám phá` tab to let me browse paginated `Destination`s and `Place`s filtered by `PlaceType` and `BudgetTier` and jump straight to `Video` or `Bản đồ`, so that discovery feels effortless.
10. As a `Traveler`, I want opening the `Đã lưu` tab to show both my offline saved `Itinerary` snapshots and my locally bookmarked favorite `Place`s without requiring an account or network sync, so that personal picks stay available offline.
11. As a `Traveler`, I want the `Video` tab to stream a continuous vertical TikTok-style feed of `Review`s across the currently selected `Destination` (and optionally filter to one `Place` when opened from an `Itinerary` stop), so that scrolling does not stop after a single `Place`.
12. As a `Traveler`, I want only the active video surface initialized and playing while inactive items are disposed, so that vertical swiping remains smooth and memory-safe on iOS and Android.
13. As a `Traveler`, I want to tap the video stage to play/pause, toggle mute, and see a thin progress bar when a direct `video_stream_url` is available, so that playback feels familiar.
14. As a `Traveler`, I want `Review` entries that only have a webpage `source_url` (without a direct `video_stream_url`) to display a full-screen Rich Story Card with creator attribution, highlights, and a button to open the original video externally, so that the app never violates platform ToS or shows broken player errors.
15. As a `Traveler`, I want to double-tap a `Video` card (with heart burst motion) or tap the right-side Liquid Glass action rail to save a `Place` to local favorites, so that I can collect places I like without logging in.
16. As a `Traveler`, I want a right-side Liquid Glass action rail button on each `Video` card to jump directly to that `Place` on the `Bản đồ` tab, so that I can see where it sits in the `Destination`.
17. As a `Traveler`, I want a right-side Liquid Glass action rail button to open a frosted-glass bottom sheet showing full `Review` highlights (`highlighted_foods`, `cost_tips`, `experience_notes`, and `Chưa kiểm chứng` verification badge), so that evidence is easy to inspect.
18. As a `Traveler`, I want a right-side Liquid Glass action rail button to copy or open the original `source_url` with `attribution`, so that I can verify the source creator when online.
19. As a `Traveler`, I want explicit network-needed state and `Chưa kiểm chứng` badges clearly preserved across the new `Video`, `Khám phá`, and `Đã lưu` UI, so that offline boundaries and unverified data are never hidden.
20. As a `Traveler`, I want all existing `BudgetMode`, `BudgetTier`, `est_cost` estimate disclaimers, PostGIS clustering, and grounded DB invariants preserved untouched, so that visual upgrades never weaken core reliability.

## Implementation Decisions

- **Navigation & Stateful Shell (ADR-0005):** Replace the single-screen scaffold with a 5-tab stateful shell (`IndexedStack`) controlled by a floating Liquid Glass capsule bottom bar (`Trang chủ`, `Bản đồ`, `Video`, `Khám phá`, `Đã lưu`). Each tab maintains independent scroll/state while sharing a coordinated active `Destination`, active `Itinerary`, focused `Place` (for `Video` → `Bản đồ` jumps), and local favorite `Place` store.
- **Hybrid Liquid Glass + Glassmorphism System:** Implement reusable Flutter glass primitives (`BackdropFilter` + multi-stop specular highlight border + subtle directional sheen + `RepaintBoundary` isolation) using pure Flutter rendering rather than experimental GPU shaders so behavior is deterministic across Android emulators, physical Android/iOS devices, and headless widget tests. Reserve prominent Liquid Glass for floating navigation, headers, primary CTAs, and the TikTok action rail; use lighter Glassmorphism cards for content density and contrast `>= 4.5:1`.
- **Theme Tokens (`ui-ux-pro-max`):** Default Light mode (`Aurora Mist`) uses sky-blue primary (`#0EA5E9` / `#0284C7`), adventure-orange accent (`#EA580C`), deep-sky foreground (`#0C4A6E`), and luminous Aurora gradient backdrop (`#DBEAFE` → `#F0F9FF` → `#FFEDD5`). Dark mode (`Night Obsidian`) adapts automatically (`#050D1A` → `#0B1E34` → `#0F172A`, `#38BDF8`, `#FB923C`, `#F8FAFC`).
- **Motion & Lottie (`motion-design-skill`):** Enforce directional easing (decelerate/ease-out for entrances and capsule glide `240–270ms`, accelerate/ease-in for exits, standard for state swaps, zero `linear` spatial curves), stagger caps (`< 500ms`), and `<= 1/3` screen drift paired with opacity. Include `lottie` dependency with self-contained JSON assets for `loading`, `saved_offline`, and `empty` states; bypass/flatten animations when system reduced-motion (`disableAnimations`) is enabled and dispose every `AnimationController`.
- **Destination-wide TikTok `Review` Feed API:** Add a paginated Rust HTTP endpoint (`GET /api/destinations/{destination_id}/reviews?offset=...&limit=...`) alongside the existing per-`Place` endpoint (`GET /api/places/{place_id}/reviews`). Reuse existing `reviews` + `review_chunks` grounding, exclude chunkless orphan rows, clamp `limit`, return compact `Place` metadata (`place_id`, `place_name`, `place_type`, `budget_tier`, `est_cost`, `lat`, `lng`) per feed item so the `Video` tab can drive map jumps and Rich Story Cards cleanly without extra round-trips.
- **Local Favorite `Place` Persistence & External Link Opening:** Persist bookmarked favorite `Place` summaries locally on-device (via `SharedPreferences`, matching existing offline snapshot storage) with zero account/auth or server sync. Add an injectable external-link opener interface (backed by `url_launcher` with clipboard fallback) so opening origin TikTok/YouTube links works cleanly on iOS + Android and remains testable in widget tests.
- **Vocabulary & Guardrails:** Enforce `GLOSSARY.md` across all UI copy, model names, and tests (using `Destination`, `Place`, `Itinerary`, `Review`, `ReviewChunk`, `BudgetMode`, `BudgetTier`, `Traveler`; avoiding all `_Avoid_` terms such as `Địa điểm`, `Location`, `Schedule`).

## Testing Decisions

- **Good tests:** Verify user-visible external behavior and invariants at public seams rather than internal widget state or animation frame ticks: tab switching & preserved state across all 5 tabs, reduced-motion fallback, local favorite `Place` persistence across restarts, `Video` → `Bản đồ` navigation jump, active-only video controller creation/disposal, Rich Story Card vs stream playback branching, offline snapshot & network-needed boundaries, and grounded `Destination` `Review` paging API responses.
- **Proposed Highest Seams (user-confirmed):**
  1. **Flutter App Seam (`TravelApp` root widget):** Inject fake/mocked `ItineraryApiClient`, `PlaceReviewsApiClient`, `DestinationsApiClient`, `ItinerarySnapshotStore`, `FavoritePlacesStore`, `ReviewVideoControllerFactory`, and `ExternalUrlLauncher` at `TravelApp` to test the entire 5-tab Liquid Glass shell, TikTok `Video` interactions, `Bản đồ` focus jump, `Khám phá` paging, `Đã lưu` offline + favorites, and reduced-motion behavior end-to-end.
  2. **Rust HTTP API Seam (`build_router_with_llm` against PostgreSQL + PostGIS):** Test `GET /api/destinations/{destination_id}/reviews` end-to-end against seeded DB rows (paginated `Destination` coverage, `Place` metadata grounding, orphan `reviews` exclusion, `404` on unknown `Destination`, `requires_network: true`, honest `verification_status`).
- **Modules to test:** Rust `reviews_api` Destination paging + `destinations_api`/`domain` invariants; Flutter 5-tab shell & Liquid Glass capsule navigation, `Video` feed (Destination + single-`Place` mode, double-tap favorite, play/pause/mute, frosted `Review` sheet, external link opening, network-needed state), `Bản đồ` focused `Place` selection, `Khám phá` discovery tab, `Đã lưu` snapshots + favorites tab, and adaptive Light/Dark + reduced-motion theme behavior.
- **Prior art:** Existing `backend/tests/reviews_paging_test.rs`, `app/test/review_video_feed_test.dart`, `app/test/saved_itinerary_snapshot_test.dart`, `app/test/itinerary_route_map_test.dart`, `app/test/vietnam_expansion_test.dart`, and `app/test/offline_packaging_smoke_test.dart` already follow these exact constructor-injected seams.

## Out of Scope

- User accounts, login/signup, cloud sync of favorites/snapshots across devices, or server-side user comments/likes/follows.
- Scraping direct `.mp4` streams from TikTok/YouTube webpages or embedding fragile third-party WebViews inside vertical `PageView` feeds.
- Experimental Impeller/Flutter GPU shader dependencies (`liquid_glass_renderer`) that risk breaking headless widget tests or x86 Android emulators.
- Adding `pgvector` or `Redis` (remains deferred per ADR-0003).
- Altering core `POST /api/itineraries/generate` budget, PostGIS clustering, or LLM guardrail logic beyond preserving compatibility.

## Further Notes

- **Design System Artifact:** `ui-ux-pro-max --design-system --persist` generates the persistent design tokens and rules (`MASTER.md`) for TravelApp to keep styling consistent across tickets.
- **ADRs:** Extends `ADR-0001`..`ADR-0004` with `ADR-0005` covering the Hybrid Liquid Glass 5-tab shell and `Destination`-wide TikTok-style `Review` feed boundaries.
- **Existing tests preservation:** All existing 33 Rust tests and 30 Flutter tests must remain green alongside new vertical-slice tests, and `tool/smoke.ps1` (`GLOSSARY.md` `_Avoid_` scan, LF migrations, `flutter analyze`, `flutter test`, `flutter build apk --debug`, `cargo fmt`, `cargo clippy`, `cargo test`) remains the release gate.

## Sau review 2026-12-02

Tickets 01–05 đã merge vào `main`. Chụp màn hình app thật + đối chiếu code thấy lệch; phần sửa nằm trong [review-fixes/spec.md](../review-fixes/spec.md):

- US 12/13: `video_stream_url` luôn rỗng nên không bao giờ phát video; mọi card là Rich Story Card. Nay phát TikTok thật bằng Embed Player ([ADR-0006](../../docs/adr/0006-tiktok-embed-player-in-video-feed.md), đảo mục Out of Scope về WebView).
- US 11: "Xem Video Review" từ `Itinerary` vẫn mở trang riêng thay vì chuyển sang tab `Video`.
- US 18: "Mở video gốc" dẫn tới link giả của dữ liệu seed.
- US 4/19: tab `Video` ở Light mode trộn app bar sáng trên feed tối, chữ thanh menu xám trên xám; Lottie `empty` hiện khối tĩnh; marker bản đồ đè nhau; chữ bị cắt/xuống dòng; chữ UI lẫn thuật ngữ dev.
