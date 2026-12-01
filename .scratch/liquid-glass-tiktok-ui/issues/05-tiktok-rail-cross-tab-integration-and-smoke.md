# 05: TikTok `Video` interactive rail integration (`Lưu Place` double-tap, `Xem trên Bản đồ`, external link opener) & full regression smoke

**What to build:** Connect the right-side Liquid Glass action rail on the TikTok `Video` tab across tabs and native capabilities: double-tap heart burst + haptic feedback and rail bookmark button wired to `FavoritePlacesStore` (reflected immediately in `Đã lưu`), `"Xem trên Bản đồ"` button jumping smoothly to the `Bản đồ` tab focused on that `Place`, external video origin opener using an injectable `ExternalUrlLauncher` seam (`url_launcher` with clipboard fallback), and full end-to-end verification across Light (`Aurora Mist`) / Dark (`Night Obsidian`), `reduced-motion`, offline boundaries, Android APK build, and `tool\smoke.ps1`.

**Blocked by:** 02 Glassmorphism `Trang chủ` (`Itinerary` + Lottie states) & `Đã lưu` (offline snapshots + local favorite `Place`s); 03 Dedicated `Bản đồ` & `Khám phá` tabs with cross-tab `Destination`/`Place` coordination; 04 `Destination`-wide `Review` paging API (`GET /api/destinations/{destination_id}/reviews`) & TikTok-style `Video` feed

**Status:** done

- [x] Right-side Liquid Glass action rail on `Video` provides touch-safe (`>= 44pt`/`48dp`) actions for `Lưu Place`, `Xem trên Bản đồ`, `Chi tiết Review` sheet, and `Mở video gốc / Chia sẻ`.
- [x] Double-tapping a `Video` card triggers heart burst animation (`reduced-motion`-safe) and saves the `Place` to `FavoritePlacesStore`, immediately visible in the `Đã lưu` tab.
- [x] Tapping `"Xem trên Bản đồ"` switches to the `Bản đồ` tab focused on that `Place`'s DB coordinates and details.
- [x] Tapping `"Mở video gốc"` launches `source_url` via injectable `ExternalUrlLauncher` (`url_launcher` in production) and falls back gracefully to clipboard copy with feedback if launching fails.
- [x] End-to-end `TravelApp` seam tests verify cross-tab flows (`Video` -> `Đã lưu`, `Video` -> `Bản đồ`, `Khám phá` -> `Video`/`Bản đồ`), Dark/Light adaptive Liquid Glass, reduced-motion, and offline boundaries without account sync.
- [x] Full `tool\smoke.ps1` (`GLOSSARY.md` `_Avoid_` scan, LF migrations, `flutter analyze`, `flutter test`, `flutter build apk --debug`, `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`) passes with zero regressions.

## Comments

- Added `ExternalUrlLauncher` (`UrlLauncherExternalUrlLauncher` backed by `url_launcher: ^6.3.3`) and `openSourceUrlWithFallback` with clipboard fallback, wired from `TravelApp` through `TravelShell` -> `ReviewVideoFeed` and `ItineraryPlannerScreen`.
- Wired right-side Liquid Glass rail actions (`>= 44pt`/`48dp` touch targets) for `Lưu Place`, `Xem trên Bản đồ`, `Chi tiết Review`, and `Mở video gốc`, plus double-tap heart burst (`AppMotion` curves + `reduced-motion` fallback + `HapticFeedback.lightImpact`) saving directly to `FavoritePlacesStore` and updating `Đã lưu` + bottom bar badge counts.
- Added end-to-end `TravelApp` seam integration tests in `app/test/tiktok_rail_integration_test.dart` and verified full `tool\smoke.ps1`.
