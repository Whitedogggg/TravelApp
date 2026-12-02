# 10: Curated TikTok Review ingestion through oEmbed

**What to build:** A curator lists public TikTok links per `Place` with an optional TravelApp note (food highlights, cost tip, experience). The ingestion worker resolves each link through TikTok oEmbed for video id, creator handle, thumbnail and caption, stores the curator note separately, and the review feed returns them. The app shows the thumbnail, the creator caption as the creator's words, and the note under "Ghi chú của TravelApp" next to the original link (ADR-0006).

**Blocked by:** 09

**Status:** ready-for-agent

- [ ] Worker seam: curated feed fixture + fake oEmbed server (injected base URL) upserts `Review`s with author, thumbnail, caption and embed id
- [ ] Curator note stored and returned separately from creator caption
- [ ] Non-TikTok/malformed links and failed oEmbed lookups are skipped and reported; re-running the same feed changes nothing
- [ ] Rust API seam: feed items carry embed id, thumbnail URL, caption, curator note
- [ ] Flutter seam: card shows thumbnail and caption; "Ghi chú của TravelApp" section is visually separate and always next to the original link
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments