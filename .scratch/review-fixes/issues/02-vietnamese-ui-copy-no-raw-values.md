# 02: Vietnamese UI copy everywhere, no raw technical values

**What to build:** Every user-visible string uses natural Vietnamese with the labels recorded in `GLOSSARY.md` ("Điểm đến", "Địa điểm", "Lịch trình", "Tiết kiệm/Thoải mái", "Mức giá: Rẻ/Vừa/Cao"), plus Vietnamese labels for `PlaceType`, time slot and movement mode. Raw wire values, coordinates, cluster ids and dev jargon ("Place DB", "Tier: saving", "morning • sightseeing", "private_car", "Cụm 0", "Review (n đoạn Review)") disappear from the UI. Backend notes shown to users are Vietnamese too.

**Blocked by:** 01

**Status:** ready-for-agent

- [ ] Widget tests at the `TravelApp` seam assert Vietnamese labels for `BudgetMode`, `BudgetTier`, `PlaceType`, time slot and movement mode on Trang chủ, Bản đồ, Video, Khám phá and Đã lưu
- [ ] Widget tests assert no raw wire values (`saving`, `comfort`, `moderate`, `eating`, `sightseeing`, `morning`, `private_car`), no "Place DB", no coordinates and no cluster ids appear in rendered text
- [ ] User-facing text produced by the backend (source-quality note, estimate note) is Vietnamese without English domain terms
- [ ] Code identifiers and docs keep `GLOSSARY.md` English terms
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments