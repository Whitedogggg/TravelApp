# Budget model + AI constrained to place_id, server-validated

Context: trục “tiết kiệm chi phí → thoải mái chi phí”, LLM sinh `Itinerary`. Chốt `BudgetMode` = `saving|comfort`, `BudgetTier` = `saving|moderate|comfort`, `est_cost` từng mục + total + currency. AI **chỉ chọn/sắp xếp `Place` từ `place_id` + toạ độ trong DB**, không tự bịa tên quán/toạ độ/giá; **Rust `serde` validate + recompute total** trước khi trả; `saving` vs `comfort` phải khác thật (chi phí ăn/ở/vé/di chuyển vs tiện nghi/thời gian nghỉ/trải nghiệm). Hard to reverse business + safety; real trade-off; chống hallucination.
