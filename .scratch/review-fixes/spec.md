# Review fixes: dữ liệu thật, TikTok phát thật, lịch trình đúng, bản đồ thật, UI tiếng Việt

**Status:** ready-for-agent
**Type:** spec

## Problem Statement

Hai spec trước ([self-guided-vietnam-travel](../self-guided-vietnam-travel/spec.md), [liquid-glass-tiktok-ui](../liquid-glass-tiktok-ui/spec.md)) đã merge vào `main`, nhưng khi chạy app thật và đối chiếu code, `Traveler` gặp một app chưa dùng được để đi du lịch thật:

- Toàn bộ `Review` là nội dung tự viết với link TikTok/YouTube và handle giả; nhiều chỗ lưu trú là tên bịa. Bấm "Mở video gốc" ra trang chết.
- Tab `Video` không bao giờ phát video: mọi card chỉ là icon + nút mở link.
- Bản đồ chỉ là lưới trống với chấm và đường; marker của các ngày đè lên nhau.
- Chi phí sai: chuyến N ngày bị tính N đêm; ăn/vé theo đầu người nhưng app không hỏi đi mấy người.
- Lịch trong ngày là khung cố định (1 điểm tham quan, 2 bữa, 1 cà phê, ngủ), không có giờ; `Place` lặp lại giữa các ngày khi `Destination` ít `Place`.
- `saving` và `comfort` chỉ khác nhau nhờ trọng số + dữ liệu seed; đường LLM không có gì bảo đảm.
- Chữ trên UI lẫn thuật ngữ dev ("Tier: saving", "Place DB", "morning • sightseeing", "Cụm 0", toạ độ thô); tab `Video` ở Light mode trộn app bar sáng trên feed tối, chữ thanh menu xám trên xám; Lottie trạng thái trống hiện khối tĩnh; nút chính khó đọc; chữ bị cắt/xuống dòng.
- "Xem Video Review" từ một `Place` trong `Itinerary` mở trang riêng thay vì tab `Video`.

## Solution

Sửa TravelApp để `Traveler` có một `Itinerary` tin được và một feed `Video` thật cho `Destination` đầu tiên (Đà Lạt):

- `Place` thật lấy từ OpenStreetMap; `Review` là video TikTok công khai được chọn tay theo từng `Place`, phát ngay trong app bằng Embed Player chính thức của TikTok (ADR-0006), kèm "Ghi chú của TravelApp" tách khỏi lời creator. Dữ liệu seed cũ thành dữ liệu mẫu chỉ dùng khi dev, gắn nhãn "Dữ liệu mẫu".
- `Itinerary` có số người, tính N−1 đêm, có giờ bắt đầu cụ thể theo thời lượng + di chuyển, không lặp `Place`, giới hạn số ngày khi thiếu `Place`, và lọc cứng chỗ ở theo `BudgetMode`. Thuật toán tất định là đường chính; LLM là tuỳ chọn (ADR-0004 sửa đổi).
- Bản đồ thật có nền đường phố; `DayRoute` từng ngày rõ ràng, marker không đè nhau.
- Toàn bộ chữ trên UI là tiếng Việt tự nhiên theo nhãn trong `GLOSSARY.md`; tab `Video` luôn tối; sửa Lottie, độ tương phản và chữ bị cắt.

## User Stories

### Dữ liệu thật và trung thực

1. As a `Traveler`, I want every `Place` in Đà Lạt to be a real place I can actually go to, so that my `Itinerary` never sends me to a business that does not exist.
2. As a `Traveler`, I want each real `Place` to show where its data came from (OpenStreetMap attribution), so that I know the source.
3. As a `Traveler`, I want each `Review` to be a real public TikTok video about that `Place`, so that the evidence is genuine.
4. As a `Traveler`, I want each `Review` to show the creator's real handle and the original TikTok link, so that I can credit and verify the creator.
5. As a `Traveler`, I want the creator's own caption shown as the creator's words, so that I can tell what the creator actually said.
6. As a `Traveler`, I want food highlights and cost tips written by TravelApp to be labelled "Ghi chú của TravelApp", so that I never mistake them for the creator's words.
7. As a `Traveler`, I want TravelApp notes to always sit next to the original link, so that I can check them against the video.
8. As a developer, I want the old seed data kept only as dev sample data, so that I can still run the app locally without real data.
9. As a `Traveler` using a dev build, I want sample `Review`s and sample `Place`s labelled "Dữ liệu mẫu", so that I never mistake them for real data.
10. As a `Traveler`, I want no "Mở video gốc" button on sample data, so that I never land on a dead link.
11. As a developer, I want sample data to use obviously fake handles and links, so that nobody mistakes it for real content.
12. As a `Traveler`, I want `Place`s or `Review`s with unknown duration, price or review count to hide those fields, so that I never see invented placeholder values.
13. As a `Traveler`, I want unverified data still marked "Chưa kiểm chứng", so that I know what to double-check.

### Curated TikTok ingestion

14. As a curator, I want to list public TikTok links per `Place` in a curated feed, so that the worker can ingest them without scraping.
15. As a curator, I want to attach a short TravelApp note (highlighted food, cost tip, experience) to each link, so that the `Review` is useful.
16. As a curator, I want the worker to fetch author, thumbnail and caption through TikTok oEmbed, so that metadata is accurate and permitted.
17. As a curator, I want non-TikTok or malformed links rejected with a clear error, so that bad entries never reach `Traveler`.
18. As a curator, I want re-running the worker on the same feed to change nothing, so that ingestion is idempotent.
19. As a curator, I want a removed or private TikTok video (oEmbed fails) to be skipped and reported, so that `Traveler` never sees a broken card.
20. As a developer, I want real Đà Lạt `Place`s ingested from OpenStreetMap through the existing Overpass connector, so that `Place` data is permitted and attributed.
21. As a developer, I want each ingested `Place` classified by `PlaceType` and `BudgetTier` with a price range, so that planning works on real data.
22. As a developer, I want the YouTube connector to use the selected `Destination`'s centre instead of always Đà Lạt, so that it is correct when used.

### Phát TikTok thật trong tab Video

23. As a `Traveler`, I want a `Review` TikTok video to play inside the `Video` tab, so that I can watch it without leaving the app.
24. As a `Traveler`, I want only the card I am looking at to load a player, so that scrolling stays smooth and memory-safe.
25. As a `Traveler`, I want other cards to show the oEmbed thumbnail, so that the feed looks alive before I swipe.
26. As a `Traveler`, I want the player removed as soon as I swipe away or leave the tab, so that videos never keep playing in the background.
27. As a `Traveler`, I want videos to start muted and unmute with one tap, so that the app never blasts sound unexpectedly.
28. As a `Traveler`, I want tap to play/pause, so that playback feels like TikTok.
29. As a `Traveler`, I want the player to hide TikTok's "related videos", so that I stay on the `Place` I am exploring.
30. As a `Traveler` offline or when the player fails, I want the existing Rich Story Card with the original link, so that I am never stuck on a blank screen.
31. As a `Traveler`, I want double-tap to save a `FavoritePlace` to keep working on a playing video, so that saving is still quick.
32. As a `Traveler`, I want "Mở video gốc" to open the real TikTok link, so that I can follow the creator.

### Lịch trình đúng

33. As a `Traveler`, I want to enter how many people are travelling (default 2), so that cost totals match my group.
34. As a `Traveler`, I want food and ticket costs multiplied by the number of people, so that totals are realistic.
35. As a `Traveler`, I want lodging cost counted per room, with rooms = people ÷ 2 rounded up, so that couples and families get sensible totals.
36. As a `Traveler`, I want an N-day trip to count N−1 nights of lodging, so that I am not charged for a night I do not stay.
37. As a `Traveler`, I want the last day to have no lodging stop, so that the plan matches reality.
38. As a `Traveler`, I want the total clearly labelled "cho N người", so that I know what the number covers.
39. As a `Traveler`, I want each stop to have a concrete start time, so that I can follow the day.
40. As a `Traveler`, I want start times to follow each `Place`'s estimated duration plus travel time from the previous stop, so that the schedule is realistic.
41. As a `Traveler`, I want meals placed at sensible meal times and lodging at night, so that the day flows naturally.
42. As a `Traveler`, I want the number of sightseeing stops per day to adapt to how long each takes, so that short visits do not leave empty afternoons.
43. As a `Traveler`, I want no `Place` repeated across days (except my lodging), so that every day feels new.
44. As a `Traveler`, I want the app to tell me the maximum number of days a `Destination` supports, and stop me going beyond it, so that I never get a repetitive `Itinerary`.
45. As a `Traveler` choosing `saving`, I want lodging never to be a `comfort`-tier `Place`, so that the budget choice is guaranteed.
46. As a `Traveler` choosing `comfort`, I want lodging never to be a `saving`-tier `Place`, so that the comfort choice is guaranteed.
47. As a `Traveler`, I want the same guarantees when an LLM is used, so that AI output cannot break my budget choice.
48. As a `Traveler`, I want the app to work fully without any LLM key, so that planning is free and predictable.
49. As a `Traveler`, I want an optional LLM (when configured) to only reorder within the validated plan and add notes, so that it improves the plan without inventing anything.

### Bản đồ thật

50. As a `Traveler`, I want a real street map under my `Itinerary` stops, so that I understand where places are.
51. As a `Traveler`, I want each day's `DayRoute` drawn in its own colour with numbered markers, so that I can follow each day.
52. As a `Traveler`, I want markers never to hide each other, so that every stop is readable and tappable.
53. As a `Traveler`, I want the map to fit my stops automatically when it opens, so that I do not have to zoom around.
54. As a `Traveler`, I want map tile attribution shown, so that the provider's terms are respected.
55. As a `Traveler` offline, I want a clear message that the map needs network, while my saved `Itinerary` list still works, so that offline limits are honest.
56. As a `Traveler`, I want "Xem trên Bản đồ" from the `Video` tab to centre the real map on that `Place`, so that the jump still works.

### UI tiếng Việt và giao diện

57. As a `Traveler`, I want all on-screen text in natural Vietnamese ("Điểm đến", "Địa điểm", "Lịch trình", "Tiết kiệm/Thoải mái", "Mức giá: Rẻ/Vừa/Cao"), so that the app reads like a Vietnamese product.
58. As a `Traveler`, I want no raw technical values on screen ("morning", "sightseeing", "private_car", "Cụm 0", coordinates, "Place DB", "Tier: saving"), so that the app does not look like a debug tool.
59. As a `Traveler`, I want stop types, time slots and movement modes shown with Vietnamese labels, so that I understand each stop.
60. As a `Traveler`, I want the `Video` tab always dark (app bar, feed and menu bar) even in Light mode, so that text is always readable.
61. As a `Traveler`, I want the empty-state, loading and saved-offline Lottie animations to actually animate, so that the app feels finished.
62. As a `Traveler`, I want the main "Tạo lịch trình" button readable with a clearly different disabled state, so that I know when I can tap it.
63. As a `Traveler`, I want buttons and chips on one line and important text not cut off, so that the layout looks tidy.
64. As a `Traveler`, I want the floating menu bar never to cover the last item of a list, so that I can reach everything.
65. As a `Traveler`, I want "Xem Video Review" on an `Itinerary` stop to switch to the `Video` tab filtered to that `Place`, with the reset chip back to the whole `Destination`, so that navigation is consistent.
66. As a `Traveler`, I want reduced-motion, dark mode and contrast rules from the previous spec preserved, so that accessibility does not regress.

## Implementation Decisions

- **Vocabulary:** code/docs use `GLOSSARY.md` terms; UI copy uses each term's Vietnamese label recorded in `GLOSSARY.md`. New terms `FavoritePlace` and `DayRoute` are used as defined there. The mechanical `_Avoid_` scan in the smoke script and CI must be updated in the same change so that "địa điểm" and "điểm đến" are allowed (they are now UI labels); the scan should read the list once instead of duplicating the regex in two places.
- **Seed data:** existing seed migrations stay for dev, but seed `Review`s and seed lodging `Place`s are rewritten to obviously synthetic handles/links and marked as sample data. Add a sample-data flag on the relevant records exposed on the wire so the UI can show "Dữ liệu mẫu" and hide external-link actions. Real Đà Lạt data is added through ingestion, not migrations.
- **Curated feed:** the existing curated permitted feed format is extended with, per entry: `place` reference, public TikTok URL, and an optional curator note (highlighted foods, cost tips, experience notes). Curator notes are stored separately from creator caption and returned on the wire as a distinct field.
- **TikTok oEmbed connector:** new permitted connector that resolves each curated TikTok URL through TikTok oEmbed (injectable base URL for tests) to get video id, author handle, thumbnail and caption. Failures (private/removed video, non-TikTok URL) skip the entry and are reported. No scraping; no MP4 download.
- **OSM `Place` ingestion:** run the existing Overpass connector for Đà Lạt with a real query; keep ODbL attribution per `Place`. Fix the YouTube connector to use the requested `Destination` centre.
- **Review feed wire contract:** feed items gain the TikTok video id (or embed id), thumbnail URL, creator caption, curator note fields, and the sample-data flag. `video_stream_url` stays for direct streams but TikTok items use the embed id.
- **TikTok player (ADR-0006):** a new `ReviewVideoSurfaceController` implementation backed by the official Embed Player in a WebView, created only for the active card through the existing controller factory, disposed on page change/tab leave, starting muted with `rel` related videos off, play/pause/mute via `postMessage`. Inactive cards render the thumbnail. Offline or player error falls back to the Rich Story Card. Adds a WebView dependency for iOS + Android.
- **Itinerary request:** add number of travellers (default 2, bounded). Response carries the travellers count and labels totals for that group.
- **Cost model:** food + tickets × travellers; lodging per room × rooms (travellers ÷ 2 rounded up) × (days − 1) nights; no lodging stop on the last day; movement unchanged. Totals still recomputed server-side and labelled as estimates.
- **Day scheduling:** each stop gets a start time derived from a day start, each `Place`'s `avg_duration_mins`, and travel time from distance; meals anchored to meal windows; lodging at night. Sightseeing count per day is flexible within the day window. Slots/time remain typed (the existing `TimeSlot` enum plus a start time).
- **No repeats + day cap:** a `Place` appears at most once per `Itinerary` (lodging excepted). The server computes the maximum supported days for a `Destination` from available `Place`s; requests above it are rejected with a clear error, and the destinations API exposes the max so the UI can cap the day selector.
- **BudgetMode lodging filter (ADR-0004 amended):** lodging is hard-filtered by `BudgetMode`; other `PlaceType`s stay scored. The validator enforces the lodging rule, no-repeat rule and slot/type sanity on LLM output too.
- **LLM role (ADR-0004 amended):** the deterministic planner is the primary path; an optional LLM may only reorder within the validated candidate set and add notes; any validation failure falls back to the deterministic plan.
- **Real map:** replace the custom-painted map with a tile-based map widget (`flutter_map`) using a hosted tile provider chosen after `/research` (MapTiler or Stadia; not OSM's public tiles). Tile source is injected so tests render without network. Show provider attribution. Per-day `DayRoute` colours, numbered markers with overlap handling, auto-fit bounds. Map needs network; offline shows a clear message.
- **UI copy and visuals:** replace raw wire values with Vietnamese labels everywhere (stop type, time slot, movement mode, `BudgetTier`, `BudgetMode`); remove coordinates and cluster ids from user-facing lists; force a dark theme scope on the `Video` tab including app bar and nav bar; fix the Lottie assets; raise primary button contrast and distinct disabled state; prevent wrapping/truncation on key buttons and chips; ensure bottom inset clearance under the floating nav bar.
- **Itinerary → Video:** "Xem Video Review" switches the shell to the `Video` tab in single-`Place` mode (same path `Khám phá` uses) instead of pushing a route; the two legacy tests asserting the pushed route are migrated.

## Testing Decisions

- **Good tests:** assert user-visible behaviour and domain invariants at the three agreed seams, not widget internals, animation frames, or private helpers.
- **Seam 1, Flutter app (`TravelApp` root, existing):** inject fake API clients, snapshot store, `FavoritePlacesStore`, `ExternalUrlLauncher`, `ReviewVideoControllerFactory` (fake TikTok embed controller) and a fake tile source. Cover: Vietnamese copy and absence of raw wire values; `Video` tab dark in Light mode; active-only player creation/disposal, muted start, fallback card offline; "Dữ liệu mẫu" label and no external link on sample items; "Ghi chú của TravelApp" separated from caption; travellers input and "cho N người" totals; start times shown; day selector capped at the destination max; "Xem Video Review" switches tab; map shows attribution and offline message.
- **Seam 2, Rust HTTP API (`build_router_with_llm` on PostgreSQL + PostGIS, existing):** cover N−1 nights, travellers multiplication and room count, no last-day lodging, increasing start times consistent with durations, no repeated `Place`, over-max days rejected and max exposed, lodging hard filter for both modes including with a fake LLM that proposes a wrong-tier lodging, feed items carrying embed id/thumbnail/caption/curator note/sample flag.
- **Seam 3, ingestion worker binary (existing):** curated TikTok feed fixture + fake oEmbed server via injected base URL; assert upserted `Review`s with author/thumbnail/caption, curator note stored separately, non-TikTok and failed oEmbed entries skipped and reported, idempotent re-run; Overpass fixture produces attributed `Place`s; YouTube connector uses the requested `Destination` centre.
- **Prior art:** `itinerary_generate_test`, `llm_guardrail_test`, `reviews_paging_test`, `vietnam_expansion_test`, `ingestion_worker_test` (Rust); `tiktok_rail_integration_test`, `review_video_feed_test`, `map_and_explore_tabs_test`, `liquid_glass_shell_test`, `offline_packaging_smoke_test` (Flutter).
- **Release gate:** `tool/smoke.ps1` + CI stay the gate; existing tests stay green except the migrated legacy route tests.

## Out of Scope

- Searching or discovering TikTok videos automatically (no permitted search API); creator OAuth via Display API.
- Downloading or proxying TikTok MP4 streams; scraping any platform.
- Real data for `Destination`s other than Đà Lạt (follow-up once the pipeline works).
- Offline map tiles or offline video.
- Accounts, login, cloud sync.
- pgvector/Redis (ADR-0003).
- Choosing the LLM provider or adding API keys.
- iOS build verification (needs macOS + Xcode).

## Further Notes

- **Decisions source:** grilling session 2026-12-02 (Q1–Q19) after reviewing both previous specs against running code and screenshots; recorded in `GLOSSARY.md`, ADR-0004 (amended), [ADR-0006](../../docs/adr/0006-tiktok-embed-player-in-video-feed.md) and `docs/agents/coding-standards.md`.
- **Pending research before the map ticket:** tile provider terms, free-tier limits, attribution requirements (MapTiler vs Stadia).
- **Human step:** the first curated batch of ~20–30 real TikTok links for Đà Lạt is proposed by the agent from public web results and approved by the user before ingestion.
- **Facts:** TikTok [Embed Player](https://developers.tiktok.com/docs/en/embed-player) (`tiktok.com/player/v1/{id}`, `postMessage` control, `rel`/`autoplay`/`controls` params) and [oEmbed](https://developers.tiktok.com/docs/en/embed-videos) need no API key; [Display API](https://developers.tiktok.com/docs/en/display-api-overview) only reads an OAuth creator's own videos.
- **Tracker:** tickets go under `.scratch/review-fixes/issues/<NN>-<slug>.md` via `/to-tickets`.
