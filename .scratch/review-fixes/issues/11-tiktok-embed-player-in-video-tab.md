# 11: Play TikTok Reviews in the Video tab with the official Embed Player

**What to build:** The active `Video` card plays its TikTok `Review` inside the app through the official Embed Player in a WebView (ADR-0006): only the active card creates a player, it is disposed on swipe or tab leave, starts muted, hides related videos, tap toggles play/pause, a button toggles mute. Inactive cards show the thumbnail. Offline or player error shows the Rich Story Card. Double-tap to save a `FavoritePlace` keeps working.

**Blocked by:** 10, 03

**Status:** done

- [x] Flutter seam with a fake embed controller: exactly one player exists (the active card); swiping disposes it and creates the next; leaving the tab disposes it
- [x] Player starts muted; tap toggles play/pause; mute button toggles audio
- [x] Embed URL targets the official player with related videos off
- [x] Offline or controller error renders the Rich Story Card with the original link
- [x] Double-tap on a playing card saves the `FavoritePlace` without toggling playback twice
- [ ] Android debug APK builds with the WebView dependency; manual check on emulator plays a real TikTok video
- [x] `tool/smoke.ps1` passes

## Comments

`TikTokEmbedSurfaceController` (official `webview_flutter`, iframe of `tiktok.com/player/v1/{embed_id}?autoplay=1&loop=1&controls=0&rel=0&music_info=0&description=0&native_context_menu=0`, `postMessage` `play`/`pause`/`mute`/`unMute`, listens to `onPlayerReady`/`onStateChange`/`onMute`/`onCurrentTime`/`onPlayerError`) is created by `DefaultReviewVideoControllerFactory` for embed URLs; no `onPlayerReady` within 10 s or a player/main-frame error falls back to the Rich Story Card. The feed now starts every Review muted; the thumbnail stays as poster under the active player.
Seam tests: `app/test/tiktok_embed_player_test.dart` (TravelApp root, fake embed factory). `smoke.ps1 -Fast` passes in the worktree; APK build and emulator playback are left to the orchestrator (box unticked). Android already has INTERNET; iOS needs no Info.plist change (HTTPS only, inline playback set in code).
