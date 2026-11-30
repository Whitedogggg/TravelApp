# TravelApp

Flutter client for **TravelApp**, one codebase for iOS + Android.

- **Offline scope:** Saved `Itinerary` snapshots (`BudgetMode`, `CostBreakdown`, `est_cost`, `Review` summaries, and DB coordinate route map) are persisted locally on device with `SharedPreferences` and reopen offline without calling the backend or AI.
- **Network-needed scope:** Generating new itineraries, refreshing `Destination` lists, and loading/streaming video `Review`s require network access.
- **No auth / no server sync:** MVP stores saved snapshots strictly on device with no login, signup, or cloud sync.

See root `AGENTS.md` and `.github/workflows/ci.yml` for verification commands:
- Android debug APK (`flutter build apk --debug`) can be built on Windows/Linux/macOS.
- iOS (`flutter build ios --no-codesign`) requires macOS + Xcode.
