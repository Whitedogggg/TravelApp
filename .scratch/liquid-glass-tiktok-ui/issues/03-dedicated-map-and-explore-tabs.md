# 03: Dedicated `Bản đồ` & `Khám phá` tabs with cross-tab `Destination`/`Place` coordination

**What to build:** Promote `Bản đồ` and `Khám phá` into first-class Glassmorphism tabs inside the 5-tab shell: `Bản đồ` shows the active `Itinerary` ordered route (or the selected `Destination`'s grounded DB `Place`s with a quick CTA to generate an `Itinerary` when none exists yet), PostGIS radius/type/`BudgetTier` filters, and focused-`Place` highlighting; `Khám phá` renders paginated Vietnam-wide `Destination` and `Place` browsing with `PlaceType`/`BudgetTier` filters, honest verification status, and quick jumps to `Bản đồ` or `Video` for any chosen `Place`.

**Blocked by:** 01 Liquid Glass + Aurora/Night theme primitives, `lottie` motion tokens & 5-tab stateful shell

**Status:** done

- [x] `Bản đồ` tab works immediately even before an `Itinerary` is generated (showing selected `Destination` `Place`s + quick generate CTA) and updates automatically when an `Itinerary` is generated or a `Place` is focused.
- [x] `Bản đồ` preserves ordered markers per day (`1..N`), route polylines, `avg_duration_mins`, known DB coordinates only, and Glassmorphism filter controls.
- [x] `Khám phá` tab provides paginated `Destination` and `Place` discovery (`hasMore` paging, `PlaceType` and `BudgetTier` filters, `source_quality_note` and `Chưa kiểm chứng` indicators).
- [x] `Khám phá` lets `Traveler` jump directly to `Bản đồ` focused on a `Place` or open `Video` filtered to that `Place`.
- [x] `TravelApp` root-seam tests verify `Bản đồ` empty/populated/focused states, `Khám phá` pagination/filtering, and cross-tab coordination without losing `Trang chủ` state.

## Comments

- **2026-12-01:** Implemented Ticket 03 (`Bản đồ` & `Khám phá` dedicated Glassmorphism tabs with cross-tab `Destination`/`Place` coordination).
  - Added [`app/lib/screens/map_tab_screen.dart`](app/lib/screens/map_tab_screen.dart) with pre-`Itinerary` grounded DB `Place` plotting, explicit network-needed retry state, Glassmorphism PostGIS radius/`PlaceType`/`BudgetTier` filters, quick `Itinerary` generation CTA, `[Lộ trình | Place DB]` mode switching, and focused-`Place` highlighting.
  - Added [`app/lib/screens/explore_tab_screen.dart`](app/lib/screens/explore_tab_screen.dart) with lazy tab activation, `hasMore` pagination for Vietnam-wide `Destination`s and `Place`s, `PlaceType`/`BudgetTier` filters, `source_quality_note` banners, `Đã kiểm chứng`/`Chưa kiểm chứng` pills, and direct cross-tab jumps to `Bản đồ` and `Video`.
  - Extracted shared primitives in [`app/lib/widgets/map_canvas_projection.dart`](app/lib/widgets/map_canvas_projection.dart) (`PostgisRadiusOption`, `MapCanvasBox`, `projectGeoCoordinates`, `paintMapGrid`) and [`app/lib/widgets/place_summary_widgets.dart`](app/lib/widgets/place_summary_widgets.dart), plus `PlanningConfig` (`app/lib/models/itinerary.dart`) and `PlaceTarget` (`app/lib/models/destination.dart`).
  - Updated [`app/lib/widgets/itinerary_route_map.dart`](app/lib/widgets/itinerary_route_map.dart), [`app/lib/screens/itinerary_planner_screen.dart`](app/lib/screens/itinerary_planner_screen.dart), and [`app/lib/screens/travel_shell.dart`](app/lib/screens/travel_shell.dart) for cross-tab coordination and preserving `Trang chủ` state.
  - Verified with Standards + Spec `/code-review`, added root-seam tests in [`app/test/map_and_explore_tabs_test.dart`](app/test/map_and_explore_tabs_test.dart), and ran full `tool\smoke.ps1` (`flutter analyze` 0 issues, `flutter test` 44/44, `flutter build apk --debug`, `cargo fmt`/`clippy`/`test` 33/33, `GLOSSARY.md` scan, PostGIS `3.7`).
