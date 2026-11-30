# 01: Prefactor scaffold + test commands

**What to build:** Flutter iOS + Android skeleton + Rust service + PostgreSQL/PostGIS + smoke test + build/lint/test commands recorded; no feature yet, repo ready for slices.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] Flutter app can run on iOS + Android skeleton; Rust service can start; PostgreSQL + PostGIS available; smoke test passes; build/lint/test commands documented; no feature behavior added yet; no pgvector/Redis by default. *(Note: iOS build/run requires macOS + Xcode; verified on Windows with `flutter analyze`, `flutter test`, and `flutter build apk --debug`.)*

## Comments

- **2026-11-30:** Verified scaffold commits `c460b38`, `9ae47f9`, `1705528` on `feature/prefactor-scaffold`. Re-ran `powershell -NoProfile -ExecutionPolicy Bypass -File tool\smoke.ps1` and all checks passed (`flutter analyze`, `flutter test` 1/1, `flutter build apk --debug`, `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`, `cargo run --quiet`, PostgreSQL + PostGIS `3.7`). Closing ticket 01.
