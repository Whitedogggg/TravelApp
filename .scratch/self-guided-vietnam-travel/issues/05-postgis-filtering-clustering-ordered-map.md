# 05: PostGIS `Destination`/`Place` filtering + clustering + ordered route map

**What to build:** radius/filter, grouping nearby `Place`s, ordered markers per day + route lines, known DB lat/lng, `avg_duration_mins`, map UI + API + tests.

**Blocked by:** 02 Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**Status:** done

- [x] `Destination`/`Place` separate; PostgreSQL + PostGIS geo queries; radius/filter; `Destination`, type, `BudgetTier`, `BudgetMode`, preferences filters; clustering/group nearby `Place`s in session; ordered markers per day + route lines; known DB coordinates only; `avg_duration_mins`; compact payload; API + Flutter + tests; no invented toạ độ.

## Comments

- Implemented PostGIS `ST_DWithin` / `ST_Distance` / `ST_ClusterDBSCAN` filtering and spatial clustering in `backend/src/lib.rs` and `backend/src/domain.rs`, keeping `Destination` and `Place` separate and `BudgetMode` distinct from `BudgetTier`.
- Added optional `radius_km`, `center_lat`, `center_lng`, `place_types`, `budget_tiers` request filters (`#[serde(default)]`) and compact `distance_from_prev_km` / `cluster_id` item fields consumed by the UI.
- Added offline-capable Flutter `ItineraryRouteMap` (`CustomPainter` + `InteractiveViewer`) with day selector, ordered markers (`1..N`), connecting polylines, DB coordinates, `avg_duration_mins`, and tap-to-inspect details, plus optional PostGIS filter controls in `ItineraryPlannerScreen`.
- Added integration tests in `backend/tests/postgis_clustering_test.rs` and widget/model tests in `app/test/itinerary_route_map_test.dart`.
