# AGENTS.md

## Trạng thái dự án

MVP vertical slice Đà Lạt (tickets 01–03) đã dựng: app Flutter (`app/`, iOS + Android), backend Rust (`backend/`, lắng nghe `0.0.0.0:3000`; Android emulator kết nối qua `10.0.2.2:3000`), và PostgreSQL + PostGIS container `travelapp-postgis`. Không thêm pgvector/Redis mặc định.

### Lệnh build, lint, test

```powershell
# App Flutter (từ app/)
flutter analyze
flutter test
flutter build apk --debug
flutter build apk
# iOS cần macOS + Xcode để verify/build:
flutter build ios

# Backend Rust (từ backend/)
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
cargo run

# PostgreSQL + PostGIS smoke
docker exec travelapp-postgis psql -U postgres -d travelapp -c "SELECT PostGIS_Version();"

# Full smoke suite (từ repo root; Windows PowerShell)
powershell -NoProfile -ExecutionPolicy Bypass -File tool\smoke.ps1
```

## Kiến trúc (đã chốt trong ADR)

TravelApp sinh `Itinerary` du lịch tự túc tại Việt Nam cho một `Destination` theo trục `BudgetMode`, dựa trên dữ liệu `Place` + `Review` đã làm sạch. Dùng đúng thuật ngữ trong `GLOSSARY.md` cho code và tài liệu.

- **Client**: Flutter (Dart), một codebase cho iOS + Android (ADR-0001).
- **Backend**: Rust; các type `serde` là hợp đồng API với client Flutter.
- **Dữ liệu**: PostgreSQL + PostGIS cho truy vấn toạ độ `Place`. pgvector và Redis hoãn lại cho đến khi đo được nhu cầu thật (ADR-0003), nên đừng mặc định thêm.
- **Ingestion chạy offline**: `/generate` chỉ đọc các bản ghi `Place`/`ReviewChunk` đã pre-index. Việc lấy dữ liệu từ mạng xã hội/video, khử trùng lặp và embedding chạy ở background worker riêng, dùng nguồn/API được phép (không scrape vi phạm ToS), lưu link gốc + attribution (ADR-0002).
- **Rào chắn cho AI**: LLM chỉ được chọn và sắp xếp các `place_id` có sẵn trong DB; không bao giờ tự bịa tên, toạ độ hay giá. Server Rust validate kết quả và tính lại tổng `est_cost` trước khi trả về. Lịch trình `saving` và `comfort` phải khác nhau thật sự (ADR-0004).
- **Enum ngân sách**: `BudgetMode` = `saving|comfort` (lựa chọn của `Traveler`); `BudgetTier` = `saving|moderate|comfort` (mức giá của một `Place`). Không được nhầm lẫn hai thứ này.

## Agent skills

### Issue tracker

Issue được lưu dưới dạng file markdown trong `.scratch/<feature>/`. Xem `docs/agents/issue-tracker.md`.

### Nhãn triage

Dùng bộ năm nhãn mặc định (needs-triage, needs-info, ready-for-agent, ready-for-human, wontfix). Xem `docs/agents/triage-labels.md`.

### Tài liệu domain

Single-context: một `GLOSSARY.md` + `docs/adr/` ở gốc repo. Xem `docs/agents/domain.md`.

### Coding standards

Quy chuẩn review & thiết kế Rust↔Flutter: xem `docs/agents/coding-standards.md`.
