# 11: Play TikTok Reviews in the Video tab with the official Embed Player

**What to build:** The active `Video` card plays its TikTok `Review` inside the app through the official Embed Player in a WebView (ADR-0006): only the active card creates a player, it is disposed on swipe or tab leave, starts muted, hides related videos, tap toggles play/pause, a button toggles mute. Inactive cards show the thumbnail. Offline or player error shows the Rich Story Card. Double-tap to save a `FavoritePlace` keeps working.

**Blocked by:** 10, 03

**Status:** ready-for-agent

- [ ] Flutter seam with a fake embed controller: exactly one player exists (the active card); swiping disposes it and creates the next; leaving the tab disposes it
- [ ] Player starts muted; tap toggles play/pause; mute button toggles audio
- [ ] Embed URL targets the official player with related videos off
- [ ] Offline or controller error renders the Rich Story Card with the original link
- [ ] Double-tap on a playing card saves the `FavoritePlace` without toggling playback twice
- [ ] Android debug APK builds with the WebView dependency; manual check on emulator plays a real TikTok video
- [ ] `tool/smoke.ps1` passes

## Comments