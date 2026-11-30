# Retro Backlog — Self-Guided Vietnam TravelApp

Danh sách các cải tiến quy trình, guardrails và tooling rút ra sau các phiên `/retro`.

## Ticket 03 (2026-11-30)

- [x] Thêm deterministic guardrails trong `tool/smoke.ps1` và `.github/workflows/ci.yml` (LF migrations, `GLOSSARY.md` `_Avoid_` scan). (`0076614`)
- [x] Tạo `docs/agents/coding-standards.md` tách judgement-call rules khỏi `AGENTS.md`. (`0076614`)

## Ticket 04 (2026-11-30)

- [x] Mở rộng `GLOSSARY.md` `_Avoid_` scan trong `tool/smoke.ps1` và `.github/workflows/ci.yml` thêm `customer`, `account`, `location`, `region`, `city-only`, `feedback`, `comment`, `embedding`, `social post`, `scrape`, `schedule`.
- [x] Thêm `-Fast` vào `tool/smoke.ps1` để bỏ qua `flutter build apk --debug` trong vòng lặp TDD nội bộ.
- [x] Hợp nhất `CLAUDE.md` trỏ về `AGENTS.md`, gỡ trạng thái ticket lỗi thời khỏi `AGENTS.md`, và thêm navigation pointer tới `spec.md` (`Testing Decisions`), `retro-backlog.md`, và `rg --files`.
- [x] Bổ sung 2 judgement-call rules vào `docs/agents/coding-standards.md`: seed placeholder phải `unverified` (`is_verified = FALSE`), và không viết negative assertion cho field ticket tương lai trong test cũ.
- [ ] **Git pre-commit hook**: Cài hook cục bộ (`.githooks/` + hướng dẫn setup) chạy kiểm tra migration LF, `GLOSSARY.md`, `cargo fmt --check` và `flutter analyze` trước khi commit.
- [ ] **Dev DB migration reset & test isolation**: Thêm script helper (ví dụ `tool/reset-migration.ps1`) cho trường hợp sửa migration chưa commit trên Windows, và cô lập dữ liệu test trong `backend/tests/` bằng transaction/schema hoặc fixture cleanup an toàn hơn.
- [ ] **Shared Rust↔Flutter JSON contract fixture**: Dùng chung một golden JSON fixture (hoặc kiểm tra chéo từ `serde` output của Rust) cho `app/test/` khi mở rộng API ở Tickets 05–06.
