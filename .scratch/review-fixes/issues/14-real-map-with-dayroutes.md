# 14: Real street map with per-day DayRoutes

**What to build:** Bản đồ and the `Itinerary` map show a real tile basemap from the provider chosen in ticket 13, with provider attribution. Each day's `DayRoute` has its own colour and numbered markers that never hide each other; the map auto-fits the stops; "Xem trên Bản đồ" from the `Video` tab centres on that `Place`. Offline shows a clear "cần mạng để xem bản đồ" message while the saved `Itinerary` list keeps working.

**Blocked by:** 13

**Status:** ready-for-agent

- [ ] Flutter seam with an injected fake tile source (no network in tests): markers numbered per day, one colour per `DayRoute`, attribution visible
- [ ] Overlapping stops (same or near-identical coordinates) remain individually visible and tappable
- [ ] Map fits all stops on open; "Xem trên Bản đồ" centres the selected `Place`
- [ ] Offline: map area shows the network-needed message; `Itinerary` list still renders
- [ ] API key read from config, not committed; manual emulator check shows real streets for Đà Lạt
- [ ] `tool/smoke.ps1` passes

## Comments