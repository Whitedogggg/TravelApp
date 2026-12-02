# 14: Real street map with per-day DayRoutes

**What to build:** Bản đồ and the `Itinerary` map show a real tile basemap from the provider chosen in ticket 13, with provider attribution. Each day's `DayRoute` has its own colour and numbered markers that never hide each other; the map auto-fits the stops; "Xem trên Bản đồ" from the `Video` tab centres on that `Place`. Offline shows a clear "cần mạng để xem bản đồ" message while the saved `Itinerary` list keeps working.

**Blocked by:** 13

**Status:** done

- [x] Flutter seam with an injected fake tile source (no network in tests): markers numbered per day, one colour per `DayRoute`, attribution visible
- [x] Overlapping stops (same or near-identical coordinates) remain individually visible and tappable
- [x] Map fits all stops on open; "Xem trên Bản đồ" centres the selected `Place`
- [x] Offline: map area shows the network-needed message; `Itinerary` list still renders
- [ ] API key read from config, not committed; manual emulator check shows real streets for Đà Lạt
- [x] `tool/smoke.ps1` passes

## Comments

- `TileMapBox` (`app/lib/widgets/tile_map.dart`) uses Stadia `alidade_smooth`/`_dark` with the `MapTileSource` injected at the `TravelApp` root (`mapTileSource`), and the key comes from `--dart-define=STADIA_API_KEY`. Tests use a fake tile provider and make no network calls (`app/test/real_map_test.dart`).
- Markers closer than one marker width on screen fan out in a ring. Attribution and status banners ignore taps. Without a key the map says "Chưa cấu hình bản đồ". When tiles fail to load it says "Cần mạng để xem bản đồ".
- The API key checkbox stays open: no Stadia key was available, so the manual emulator check for real Đà Lạt streets was skipped.
