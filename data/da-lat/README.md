# Dữ liệu thật Đà Lạt

Đầu vào tái lập được cho `Place` thật (OpenStreetMap, ODbL) và `Review` TikTok đã được người dùng duyệt (ticket 12). Không có bản dump DB.

- `overpass.ql`: truy vấn Overpass (ăn uống/cà phê trong 6 km; tham quan, chợ, lưu trú, thác trong 15 km quanh trung tâm).
- `osm-nominatim-places.json`: 3 `Place` OSM không nằm trong kết quả Overpass, tra bằng Nominatim (Thiền Viện Trúc Lâm, Hồ Xuân Hương, Mê Linh Coffee Garden).
- `tiktok-feed.json`: chỉ các link TikTok đã duyệt, `place_id` = id OSM (`osm-<type>-<id>`), `curator_note` là "Ghi chú của TravelApp".

Nạp vào DB đang trỏ bởi `DATABASE_URL` (từ `backend/`; gọi Overpass thật một lần, chạy lại không đổi dữ liệu):

```powershell
cargo run --bin ingestion_worker -- --once --destination "Đà Lạt" --overpass-ql (Get-Content -Raw ..\data\da-lat\overpass.ql) --feed ..\data\da-lat\osm-nominatim-places.json --tiktok-feed ..\data\da-lat\tiktok-feed.json
```

Giá không có trong OSM thì để trống (không bịa). Khi `Destination` có `Place` thật, dữ liệu mẫu bị ẩn khỏi `Itinerary` và tab `Video`.
