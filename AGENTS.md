# AGENTS.md

## Quy tắc ưu tiên: graphify

- **Luôn ưu tiên `graphify` trước khi đọc/tìm code diện rộng**: Nếu `graphify-out/graph.json` tồn tại, chạy `graphify query "<câu hỏi>"` (hoặc `graphify path "<A>" "<B>"` / `graphify explain "<concept>"`) trước khi dùng `rg`/grep hay đọc hàng loạt file; đưa quy tắc này vào prompt của mọi subagent khám phá codebase.
- **Đọc có mục tiêu**: Chỉ mở file nguồn tại đúng file/dòng mà `graphify` (hoặc kết quả đọc trước đó) đã định vị; chỉ đọc [GRAPH_REPORT.md](graphify-out/GRAPH_REPORT.md) khi cần bức tranh kiến trúc tổng thể.
- **Giữ đồ thị luôn mới**: Nếu `graphify-out/graph.json` chưa có (máy/clone mới), dựng bằng `/graphify` (hoặc `graphify update .`); sau khi sửa code, chạy `graphify update .` (máy dev đã cài git `post-commit` hook tự rebuild).

## Môi trường & lệnh kiểm tra

- **Client**: `app/` (Flutter, iOS + Android). **Backend**: `backend/` (Rust, `0.0.0.0:3000`; Android emulator dùng `10.0.2.2:3000`). **DB**: PostgreSQL + PostGIS container `travelapp-postgis` (chưa dùng `pgvector`/`Redis` theo ADR-0003).
- **Liệt kê file nguồn**: Dùng `rg --files` (hoặc bỏ qua `backend/target/`, `app/build/`, `.dart_tool/`) để tránh quét nhầm build artifacts.
- **SQL migrations (`backend/migrations/*.sql`)**: Bắt buộc dùng LF (`\n`). Trên Windows, đổi CRLF→LF ngay sau khi tạo file trước khi chạy `sqlx::migrate!`.

```powershell
# Inner loop nhanh (bỏ qua build APK ~40s; chạy LF + glossary + PostGIS + analyze + flutter test + fmt + clippy + cargo test)
powershell -NoProfile -ExecutionPolicy Bypass -File tool\smoke.ps1 -Fast

# Full smoke suite (thêm flutter build apk --debug; chạy trước khi hoàn tất ticket)
powershell -NoProfile -ExecutionPolicy Bypass -File tool\smoke.ps1

# App Flutter (từ app/) / Backend Rust (từ backend/)
flutter analyze; flutter test; flutter build apk --debug   # iOS cần macOS + Xcode: flutter build ios
cargo fmt --check; cargo clippy --all-targets -- -D warnings; cargo test; cargo run

# Nạp dữ liệu thật Đà Lạt (OSM + TikTok đã duyệt) vào DB của DATABASE_URL, từ backend/ — xem data/da-lat/README.md
cargo run --bin ingestion_worker -- --once --destination "Đà Lạt" --overpass-ql (Get-Content -Raw ..\data\da-lat\overpass.ql) --feed ..\data\da-lat\osm-nominatim-places.json --tiktok-feed ..\data\da-lat\tiktok-feed.json
```

## Navigation pointers

- **Ngôn ngữ domain & quyết định kiến trúc**: Đọc [GLOSSARY.md](GLOSSARY.md) (tránh mọi từ `_Avoid_`, phân biệt `BudgetMode` vs `BudgetTier`) và [docs/adr/](docs/adr/) trước khi khám phá code (chi tiết quy ước đọc: [docs/agents/domain.md](docs/agents/domain.md)).
- **Spec & pre-agreed TDD seams**: Xem [spec.md](.scratch/self-guided-vietnam-travel/spec.md) (mục `Testing Decisions` định nghĩa core seam `POST /api/itineraries/generate` + subordinate Flutter/worker seams).
- **Issue tracker & nhãn triage**: Ticket lưu trong `.scratch/<feature>/issues/`; xem [docs/agents/issue-tracker.md](docs/agents/issue-tracker.md) và [docs/agents/triage-labels.md](docs/agents/triage-labels.md).
- **Coding standards (cho `/code-review` & thiết kế Rust↔Flutter)**: Xem [docs/agents/coding-standards.md](docs/agents/coding-standards.md).
- **Retro backlog (cải tiến quy trình & tooling)**: Xem [retro-backlog.md](.scratch/self-guided-vietnam-travel/retro-backlog.md).
