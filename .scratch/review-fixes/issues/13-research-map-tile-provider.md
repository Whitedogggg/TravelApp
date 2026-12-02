# 13: Research map tile provider

**What to build:** A cited research note comparing MapTiler and Stadia Maps for a Flutter iOS + Android app using `flutter_map`: terms of use for mobile apps, free-tier limits, pricing beyond it, attribution requirements, API key handling, and Vietnam map quality. Ends with a recommendation the map ticket can follow.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] Research file under `docs/research/` with primary-source links for every claim
- [x] Covers terms, free tier, pricing, attribution, key handling and a recommendation
- [x] Notes why OSM public tiles are not used (tile usage policy)

## Comments

Research in `docs/research/map-tile-provider-research.md`. Recommendation: Stadia Maps raster tiles (`alidade_smooth`), key via `--dart-define=STADIA_API_KEY`, attribution `© Stadia Maps © OpenMapTiles © OpenStreetMap`; MapTiler is the fallback (about 5x the cost per tile with flutter_map).
Open: check how the tiles show Hoàng Sa / Trường Sa before release; a Stadia key cannot be bound to the app.
