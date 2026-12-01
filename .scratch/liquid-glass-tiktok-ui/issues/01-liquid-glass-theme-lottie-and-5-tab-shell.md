# 01: Liquid Glass + Aurora/Night theme primitives, `lottie` motion tokens & 5-tab stateful shell

**What to build:** Reusable Flutter Liquid Glass / Glassmorphism primitives (`AuroraBackdrop`, `GlassSurface`, `LiquidGlassCapsule` with specular rim highlight and `RepaintBoundary` isolation), `Aurora Mist` light + `Night Obsidian` dark adaptive themes matching `MASTER.md`, `motion-design-skill` timing/easing tokens with `reduced-motion` (`disableAnimations`) support, `lottie` package with self-contained JSON assets (`loading`, `saved_offline`, `empty`), and a 5-tab stateful bottom navigation shell (`Trang chủ`, `Bản đồ`, `Video`, `Khám phá`, `Đã lưu`) wrapping existing views so the app remains green and interactive immediately.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] Hybrid Liquid Glass primitives (`BackdropFilter` + multi-stop specular rim + sheen + `RepaintBoundary`) and frosted Glassmorphism card surface created without experimental Flutter GPU shader dependencies.
- [x] `Aurora Mist` light theme (sky blue `#0EA5E9` + adventure orange `#EA580C`, contrast `>= 4.5:1`) and automatic `Night Obsidian` dark mode theme wired at app root.
- [x] `motion-design-skill` curves/durations (directional ease-out/ease-in, no `linear` spatial curves, stagger cap `< 500ms`) and `MediaQuery.disableAnimations` fallback implemented and controller disposal verified.
- [x] `lottie` dependency added with self-contained local JSON assets (`loading`, `saved_offline`, `empty`) rendering cleanly in tests and APK builds.
- [x] 5-tab stateful shell (`Trang chủ`, `Bản đồ`, `Video`, `Khám phá`, `Đã lưu`) with morphing Liquid Glass capsule bottom bar (`>= 44pt`/`48dp` touch targets) preserves tab state across switches and keeps all existing tests passing.

## Comments

- **2026-12-01:** Implemented Liquid Glass / Glassmorphism primitives (`AuroraBackdrop`, `GlassSurface`, `LiquidGlassCapsule`), `Aurora Mist` / `Night Obsidian` adaptive themes, `AppMotion` tokens + `StaggeredEntrance`, `lottie` 3.8.2 with local JSON assets (`loading`, `saved_offline`, `empty`), and the 5-tab stateful `TravelShell` + `LiquidGlassBottomBar`. Ran Standards + Spec `/code-review`, fixed light-mode contrast (`#0369A1`/`#0C4A6E` >= 4.5:1), preserved `Bản đồ` tab state in `IndexedStack`, and verified full `tool\smoke.ps1` (`flutter analyze` 0 issues, `flutter test` 36/36, `flutter build apk --debug`, `cargo fmt`/`clippy`/`test` 33/33, `GLOSSARY.md` scan, PostGIS 3.7).
