# 04: "Xem Video Review" on an Itinerary stop switches to the Video tab

**What to build:** Tapping "Xem Video Review" on a `Place` in the `Itinerary` switches the shell to the `Video` tab in single-`Place` mode with the reset chip back to the whole `Destination`, exactly like opening from Khám phá, instead of pushing a separate page.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] Widget test at the `TravelApp` seam: tapping "Xem Video Review" on a stop selects the `Video` tab, filters to that `Place`, and shows the reset-to-`Destination` chip
- [x] No separate route is pushed; the bottom menu bar stays visible
- [x] Offline reopened snapshot: tapping it shows the network-needed state inside the `Video` tab without losing the snapshot
- [x] The two legacy tests asserting the pushed route/`Navigator.pop()` are migrated to the new behaviour
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

- `ItineraryPlannerScreen` now takes `onOpenPlaceVideo` (`PlaceTarget`); the shell routes it to `_handleOpenPlaceVideo`, the same path Khám phá uses. The pushed `MaterialPageRoute` and the now-unused planner params (`reviewsApiClient`, `videoControllerFactory`, `externalUrlLauncher`) are removed.
- Migrated `review_video_feed_test` (Video tab selected, bar hit-testable, reset chip, player disposed on leaving tab) and `offline_packaging_smoke_test` (network-needed state inside Video tab, snapshot kept on return to Trang chủ). `smoke.ps1 -Fast` green.
