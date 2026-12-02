# 02: Vietnamese UI copy everywhere, no raw technical values

**What to build:** Every user-visible string uses natural Vietnamese with the labels recorded in `GLOSSARY.md` ("Điểm đến", "Địa điểm", "Lịch trình", "Tiết kiệm/Thoải mái", "Mức giá: Rẻ/Vừa/Cao"), plus Vietnamese labels for `PlaceType`, time slot and movement mode. Raw wire values, coordinates, cluster ids and dev jargon ("Place DB", "Tier: saving", "morning • sightseeing", "private_car", "Cụm 0", "Review (n đoạn Review)") disappear from the UI. Backend notes shown to users are Vietnamese too.

**Blocked by:** 01

**Status:** done

- [x] Widget tests at the `TravelApp` seam assert Vietnamese labels for `BudgetMode`, `BudgetTier`, `PlaceType`, time slot and movement mode on Trang chủ, Bản đồ, Video, Khám phá and Đã lưu
- [x] Widget tests assert no raw wire values (`saving`, `comfort`, `moderate`, `eating`, `sightseeing`, `morning`, `private_car`), no "Place DB", no coordinates and no cluster ids appear in rendered text
- [x] User-facing text produced by the backend (source-quality note, estimate note) is Vietnamese without English domain terms
- [x] Code identifiers and docs keep `GLOSSARY.md` English terms
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

- Labels live once on each enum in `app/lib/models/itinerary.dart` (`displayLabel`, plus `BudgetTier.priceLabel` = "Mức giá: …"); screens only read them.
- `app/test/vietnamese_ui_copy_test.dart` walks all five tabs and scans every rendered string for wire values, English domain terms, coordinates and "Cụm"; backend tests assert `cost_label`/`source_quality_note` carry no Place/Destination/Itinerary/DB/unverified.
- Copy renames (e.g. "Tạo Itinerary" → "Tạo lịch trình") were applied to existing tests; parallel tickets asserting old strings will need the same rename on merge.
