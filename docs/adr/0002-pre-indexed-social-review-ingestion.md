# Pre-indexed social/video review ingestion, not realtime scraping in core

Context: yêu cầu “auto search các trang mạng xã hội” + TikTok `Review`. Không block `Traveler`. Chọn core `/generate` chỉ đọc `Place`/`ReviewChunk` đã clean/pre-indexed trong DB; ingestion (nguồn được phép/third-party API, không raw scrape vi phạm ToS, không nhồi vào request mobile) + khử trùng + embedding chạy tách background worker; lưu link gốc + attribution. Hard to reverse + real trade-off (latency/ToS/chất lượng dữ liệu).
