# 11: iOS + Android packaging + offline smoke + no account sync

**What to build:** Flutter builds for iOS + Android, saved `Itinerary` + `Review`/video offline limits smoke, no account sync, no claimed build commands until scaffolded, tests.

**Blocked by:** 07 Saved `Itinerary` + snapshot + offline basic view; 08 Smooth `Review` video + source links + paging; 10 Vietnam-wide expansion + source quality + scale

**Status:** done

- [x] Flutter iOS + Android packaging; saved `Itinerary` offline smoke; `Review`/video/social network-needed state; offline limits clear; no account sync; no auth unless separately decided; no claimed build commands until scaffolded + tested; tests.

## Comments

- **2026-11-30**: Audited and fixed Android + iOS packaging (`app/android/app/src/main/AndroidManifest.xml` added `INTERNET` permission + `TravelApp` label; `app/ios/Runner/Info.plist` aligned `CFBundleDisplayName` to `TravelApp` and added `NSAppTransportSecurity.NSAllowsLocalNetworking` for local dev HTTP while enforcing HTTPS in prod; updated `app/README.md` and `.github/workflows/ci.yml`). Added explicit offline-scope helper text in `ReviewVideoFeed` when video `Review` loading fails offline, and added `app/test/offline_packaging_smoke_test.dart` covering packaging config parity, reopening saved `ha-noi` snapshots when all API clients fail (`generateCalls == 0`), offline video `Review` network-needed state + retry, and zero auth/cloud-sync controls.
- **Verification scope (Windows host)**: `flutter analyze`, `flutter test`, and `flutter build apk --debug` compiled and passed directly on Windows; `flutter build ios --no-codesign` requires macOS + Xcode and was NOT compiled on Windows (iOS packaging verified by inspecting `Info.plist`, `project.pbxproj`, `AppDelegate.swift`, `SceneDelegate.swift`, and automated packaging config assertions).
