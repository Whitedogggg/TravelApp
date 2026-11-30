# 07: Saved `Itinerary` + snapshot + offline basic view

**What to build:** generated `Itinerary` saved, reopen without AI/regenerate, local offline saved snapshot on iOS + Android, offline limited to saved `Itinerary`, no account sync MVP, tests.

**Blocked by:** 02 Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**Status:** done

- [x] generated `Itinerary` saved; snapshot reopen without AI/regenerate; local offline saved `Itinerary` on iOS + Android; offline scope limited to saved/generated `Itinerary`; no video/social/map offline guarantee; no account sync MVP; `BudgetMode`, costs, `Review` summaries retained; tests.

## Comments

- Implemented full `toJson()` round-trip serialization on `ReviewSource`, `PlaceReviewSummary`, `CostBreakdown`, `ItineraryItem`, `ItineraryDay`, and `Itinerary` in `app/lib/models/itinerary.dart`.
- Added `SavedItinerarySnapshot`, `ItinerarySnapshotStore`, `InMemoryItinerarySnapshotStore`, and `SharedPreferencesItinerarySnapshotStore` (backed by `shared_preferences: ^2.5.5` for local iOS + Android persistence without server sync) in `app/lib/services/itinerary_snapshot_store.dart`.
- Added `SavedItinerariesScreen` (`app/lib/screens/saved_itineraries_screen.dart`), `'Lưu offline'` save action, `'Đã lưu'` AppBar entry, direct offline reopen without calling `ItineraryApiClient.generateItinerary`, and explicit offline-scope notice in `app/lib/screens/itinerary_planner_screen.dart` + `app/lib/main.dart`.
- Added unit and widget tests in `app/test/saved_itinerary_snapshot_test.dart` verifying JSON round-trip, `SharedPreferencesItinerarySnapshotStore` persistence/reload/delete, and offline reopen with failing API client.
