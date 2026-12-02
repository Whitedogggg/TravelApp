# Primary-Source Research: Map Tile Provider for `flutter_map`

Research date: `2026-12-02` (for Tickets `13` and `14`).
Every claim below links the primary page it came from (fetched 2026-12). Prices are USD and may change; re-check the pricing pages before buying a plan.

---

## 1. Comparison

The app draws a raster `TileLayer` in `flutter_map` on iOS and Android. It does not use a vendor SDK, so usage is billed per tile request.

| | **Stadia Maps** | **MapTiler Cloud** |
| :--- | :--- | :--- |
| **Mobile app use** | Mobile apps (iOS, Android) are a supported case and use API key auth ([auth docs](https://docs.stadiamaps.com/authentication/)) | Native apps are supported, and keys are protected by User-Agent ([key protection](https://docs.maptiler.com/guides/maps-apis/maps-platform/how-to-protect-your-map-key/)) |
| **Free tier** | 200,000 credits/month. A raster or vector tile costs 1 credit. **Commercial use is not allowed** ([pricing](https://stadiamaps.com/pricing/)) | 100k API requests/month (also 5k map sessions). The service pauses when the quota runs out. **Commercial use is not allowed**, and the MapTiler logo is required ([pricing](https://www.maptiler.com/cloud/pricing/)) |
| **How `flutter_map` usage is metered** | 1 credit per tile ([pricing](https://stadiamaps.com/pricing/)) | Third-party clients are billed **per request, not per session**. A 256px tile counts as 1 request, including @2x. A 512px tile counts as 4 requests ([map session docs](https://docs.maptiler.com/guides/maps-apis/maps-platform/what-is-map-session-in-maptiler-cloud/)) |
| **Paid pricing** | Starter $20/mo for 1M credits. Standard $80/mo for 7.5M. Professional $250/mo for 25M. Usage caps prevent "billing shock" ([pricing](https://stadiamaps.com/pricing/)) | Flex $30/mo for 500k requests and 25k sessions. Overage is $0.15 per 1k requests and is charged automatically at month end ([pricing](https://www.maptiler.com/cloud/pricing/)) |
| **Cost per 1M raster tiles (entry paid plan)** | about $20 | about $30 + 500k × $0.15/1k = about $105 |
| **Required attribution** | `© Stadia Maps © OpenMapTiles © OpenStreetMap`, with links if possible ([attribution](https://docs.stadiamaps.com/attribution/)) | `© MapTiler © OpenStreetMap contributors` ([copyright](https://www.maptiler.com/copyright/)). The free plan also needs the MapTiler logo ([pricing](https://www.maptiler.com/cloud/pricing/)) |
| **API key on mobile** | A key goes in the `api_key` query parameter. You cannot bind the key to an app. Stadia advises: avoid shipping the key in the binary when you can, store it in Keychain/Keystore, rotate it, and watch the dashboard for spikes ([auth docs](https://docs.stadiamaps.com/authentication/)) | A key goes in the `?key=` parameter. It can be limited to an **Allowed User-Agent** substring, and only requests whose User-Agent matches are served ([key protection](https://docs.maptiler.com/guides/maps-apis/maps-platform/how-to-protect-your-map-key/)). The User-Agent can be spoofed, so this slows abuse but does not stop it |
| **Vietnam coverage** | Map data comes from OpenStreetMap through OpenMapTiles ([attribution](https://docs.stadiamaps.com/attribution/)) | Map data comes from OpenStreetMap ([copyright](https://www.maptiler.com/copyright/)) |
| **`flutter_map` integration** | Has an official `flutter_map` guide from both sides ([Stadia guide](https://docs.stadiamaps.com/native-multiplatform/flutter-map/), [fleaflet guide](https://docs.fleaflet.dev/tile-servers/using-stadia-maps-1.md)). The raster XYZ URL "needs no extra configuration". Use `@2x` in place of `{r}` for retina. Max zoom is 20 | Has no page in the `flutter_map` docs ([index](https://docs.fleaflet.dev/llms.txt)). Uses the standard XYZ template `https://api.maptiler.com/maps/{mapId}/{tileSize}/{z}/{x}/{y}{scale}.png?key=…`, which offers 256 or 512 tiles and `@2x` ([Maps API](https://docs.maptiler.com/cloud/api/maps/)) |

**Vietnam data quality.** Both providers render the same OpenStreetMap data, so streets and POIs in Đà Lạt look about the same on either. The real difference is the cartographic style, not the data. Neither provider publishes a Vietnam-specific quality statement, so this is not a deciding factor.

## 2. Why not OSM's public tiles (`tile.openstreetmap.org`)

- Commercial services get no guarantee: "Availability is best-effort: there is no SLA or guarantee." The policy also warns that "access may be withdrawn at any point: you may no longer be able to serve your paying customers" ([OSMF tile usage policy](https://operations.osmfoundation.org/policies/tiles/)).
- Every app must send a unique User-Agent, and generic clients get blocked. "Offline use is not permitted" ([policy](https://operations.osmfoundation.org/policies/tiles/)).
- `flutter_map` used to be the largest single User-Agent on the OSM servers, at about 1,610 tiles/second. Unidentified `flutter_map` apps now receive blocked tiles unless `TileLayer.userAgentPackageName` is set. The page states that the server "is NOT free to use by everyone" ([fleaflet: using OSM direct](https://docs.fleaflet.dev/tile-servers/using-openstreetmap-direct)).

The spec already rules this option out (spec "Real map": "not OSM's public tiles"). The policy above is the reason.

## 3. Recommendation for Ticket 14

**Use Stadia Maps raster tiles (`alidade_smooth`, plus `alidade_smooth_dark` for dark mode).** Both `flutter_map` and Stadia document this setup. On paid plans it costs about 5× less per tile than MapTiler with `flutter_map`. Its fixed credit pool caps spending.

Keep MapTiler as the fallback. Because the tile source is injected, switching is a one-line URL/attribution swap.

Config notes:

1. **Tile source is injected** (spec seam 1). Production uses a `NetworkTileProvider` with the URL
   `https://tiles.stadiamaps.com/tiles/alidade_smooth/{z}/{x}/{y}{r}.png?api_key={api_key}`, with `additionalOptions: {'api_key': key}`, `retinaMode: RetinaMode.isHighDensity(context)`, and `maxZoom`/`maxNativeZoom: 20` ([Stadia guide](https://docs.stadiamaps.com/native-multiplatform/flutter-map/), [fleaflet](https://docs.fleaflet.dev/tile-servers/using-stadia-maps-1.md)). Tests use a fake/asset provider with no network.
2. **Key:** read it with `String.fromEnvironment('STADIA_API_KEY')`, the same pattern as `API_BASE_URL` in `app/lib/services/itinerary_api_client.dart`. Never commit the key. If the key is empty in dev, show the offline/"map needs network" message rather than calling OSM.
3. **Set `userAgentPackageName`** to the app id anyway. This is good practice, and it is what lets you use MapTiler's User-Agent key restriction if you switch.
4. **Attribution:** use `RichAttributionWidget` with `© Stadia Maps`, `© OpenMapTiles` and `© OpenStreetMap`, each linked to its page (`https://stadiamaps.com/attribution/`, `https://openmaptiles.org/`, `https://www.openstreetmap.org/copyright`) ([attribution](https://docs.stadiamaps.com/attribution/), [fleaflet attribution layer](https://docs.fleaflet.dev/layers/attribution-layer.md)). The widget test asserts that this text is present.
5. **Plan:** the Free plan is for development only, because it forbids commercial use. Move to Starter ($20/mo) before any public or commercial release ([pricing](https://stadiamaps.com/pricing/)).
6. **No tile prefetch or offline caching.** Offline maps are out of scope (spec), and the map shows the offline message.

## 4. Open questions

- **Hoàng Sa / Trường Sa labelling.** A map shown to Vietnamese users may have to show these archipelagos the way Vietnam requires. Neither provider's docs cover this. Check the rendered tiles at low zoom over the South China Sea / Biển Đông before release. If the labelling is unacceptable, the fallback is a custom style (MapTiler) or self-hosted tiles.
- **Key exposure.** Stadia keys cannot be bound to an app, so a key extracted from the APK/IPA can be reused. The credit cap limits the damage. Rotate the key if the dashboard shows a usage spike.
