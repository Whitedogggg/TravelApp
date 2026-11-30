# TravelApp

App du lịch tự túc cho Việt Nam: `Traveler` chọn một `Destination`, app sinh `Itinerary` trên trục `BudgetMode`, dựa trên `Place` + `Review` đã làm sạch từ video/MXH. Scope ban đầu: Vietnam-wide; ship MVP một vertical slice rồi mở rộng.

## Language

**Traveler**:
Người dùng app để lập và lưu chuyến đi.
_Avoid_: Customer, account, buyer

**Destination**:
Tỉnh/thành trong Việt Nam mà `Traveler` muốn đi; phạm vi của một `Itinerary`. Scope ban đầu: toàn Việt Nam.
_Avoid_: Location, region, city-only, điểm đến

**Place**:
Một địa điểm cụ thể (POI) ăn uống, tham quan, lưu trú hoặc cà phê, có toạ độ, loại hình, `BudgetTier`, thời lượng ước tính.
_Avoid_: POI, spot, venue, địa điểm

**Review**:
Nội dung user-generated về một `Place`: món nổi bật, tip chi phí, trải nghiệm, link nguồn gốc.
_Avoid_: Feedback, comment

**ReviewChunk**:
Một đoạn `Review` đã tách để truy xuất ngữ nghĩa và khử trùng lặp, kèm nguồn gốc/attribution; không phải video thô.
_Avoid_: Embedding, social post, scrape

**BudgetMode**:
Trục chọn của `Traveler` cho một `Itinerary`: `saving` (tiết kiệm chi phí) hoặc `comfort` (thoải mái chi phí); tách khỏi preferences.
_Avoid_: BudgetTier, price_mode, filter

**BudgetTier**:
Phân loại chi phí tham chiếu của một `Place`: `saving`, `moderate`, hoặc `comfort`, kèm khoảng giá.
_Avoid_: BudgetMode, price level

**Itinerary**:
Lịch trình sinh hoặc lưu cho một `Destination`, số ngày, `BudgetMode`, preferences; theo ngày/khung giờ gồm `Place`, chi phí ước tính, link `Review`; snapshot để mở lại offline.
_Avoid_: Schedule, trip plan, route
