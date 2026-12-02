# TravelApp

App du lịch tự túc cho Việt Nam: `Traveler` chọn một `Destination`, app sinh `Itinerary` trên trục `BudgetMode`, dựa trên `Place` + `Review` đã làm sạch từ video/MXH. Scope ban đầu: Vietnam-wide; ship MVP một vertical slice rồi mở rộng.

## Language

**Traveler**:
Người dùng app để lập và lưu chuyến đi.
_Avoid_: Customer, account, buyer

**Destination**:
Tỉnh/thành trong Việt Nam mà `Traveler` muốn đi; phạm vi của một `Itinerary`. Scope ban đầu: toàn Việt Nam. Người dùng thấy là "Điểm đến".
_Avoid_: Location, region, city-only

**Place**:
Một nơi cụ thể `Traveler` có thể đến (quán ăn, điểm tham quan, chỗ lưu trú, quán cà phê), có toạ độ, loại hình, `BudgetTier`, thời lượng ước tính. Người dùng thấy là "Địa điểm".
_Avoid_: POI, spot, venue

**FavoritePlace**:
Một `Place` mà `Traveler` đánh dấu để xem lại; chỉ nằm trên máy, không cần tài khoản. Khác với `Itinerary` đã lưu.
_Avoid_: bookmark, wishlist, like

**Review**:
Nội dung user-generated về một `Place`: món nổi bật, tip chi phí, trải nghiệm, link nguồn gốc.
_Avoid_: Feedback, comment

**ReviewChunk**:
Một đoạn `Review` đã tách để truy xuất ngữ nghĩa và khử trùng lặp, kèm nguồn gốc/attribution; không phải video thô.
_Avoid_: Embedding, social post, scrape

**BudgetMode**:
Trục chọn của `Traveler` cho một `Itinerary`: `saving` (tiết kiệm chi phí) hoặc `comfort` (thoải mái chi phí); tách khỏi preferences. Người dùng thấy là "Tiết kiệm" / "Thoải mái".
_Avoid_: BudgetTier, price_mode, filter

**BudgetTier**:
Phân loại chi phí tham chiếu của một `Place`: `saving`, `moderate`, hoặc `comfort`, kèm khoảng giá. Người dùng thấy là "Mức giá: Rẻ / Vừa / Cao".
_Avoid_: BudgetMode, price level

**Itinerary**:
Lịch trình sinh hoặc lưu cho một `Destination`, số ngày, `BudgetMode`, preferences; theo ngày/khung giờ gồm `Place`, chi phí ước tính, link `Review`; snapshot để mở lại offline. Người dùng thấy là "Lịch trình".
_Avoid_: Schedule, trip plan, route

**DayRoute**:
Đường đi có thứ tự qua các `Place` của một ngày trong `Itinerary`, dùng để hiển thị trên bản đồ; không phải từ đồng nghĩa của `Itinerary`.
_Avoid_: path, đường đi
