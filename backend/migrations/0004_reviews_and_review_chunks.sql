CREATE TABLE IF NOT EXISTS reviews (
    review_id TEXT PRIMARY KEY,
    place_id TEXT NOT NULL REFERENCES places(place_id) ON DELETE CASCADE,
    source_url TEXT NOT NULL,
    attribution TEXT NOT NULL,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (place_id, source_url),
    UNIQUE (review_id, place_id)
);

CREATE INDEX IF NOT EXISTS idx_reviews_place_id ON reviews (place_id);

CREATE TABLE IF NOT EXISTS review_chunks (
    chunk_id TEXT PRIMARY KEY,
    review_id TEXT NOT NULL,
    place_id TEXT NOT NULL REFERENCES places(place_id) ON DELETE CASCADE,
    chunk_index INTEGER NOT NULL CHECK (chunk_index >= 0),
    cleaned_text TEXT NOT NULL,
    content_hash TEXT NOT NULL,
    highlight_food TEXT,
    cost_tip TEXT,
    experience_note TEXT,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (place_id, content_hash),
    FOREIGN KEY (review_id, place_id) REFERENCES reviews(review_id, place_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_review_chunks_place_id ON review_chunks (place_id);

-- Seeded pre-indexed records use placeholder source URLs and are marked unverified (FALSE)
-- until real permitted ingestion (Ticket 09) verifies live source attribution.
INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified)
VALUES
    ('rev-dl-bm-1', 'dl-banh-mi-xiu-mai-bh', 'https://www.tiktok.com/@dalatangi/video/731001', '@dalatangi (TikTok)', FALSE),
    ('rev-dl-bm-2', 'dl-banh-mi-xiu-mai-bh', 'https://www.youtube.com/watch?v=dlbm002', 'Ẩm Thực Đà Lạt (YouTube)', FALSE),
    ('rev-dl-lg-1', 'dl-lau-ga-la-e-tao-ngo', 'https://www.tiktok.com/@reviewdalat/video/731002', '@reviewdalat (TikTok)', FALSE),
    ('rev-dl-cn-1', 'dl-com-nieu-nhu-ngoc', 'https://www.youtube.com/watch?v=dlcn003', 'Đi Đâu Đà Lạt (YouTube)', FALSE),
    ('rev-dl-nn-1', 'dl-nem-nuong-ba-hung', 'https://www.tiktok.com/@anvatdalat/video/731004', '@anvatdalat (TikTok)', FALSE),
    ('rev-dl-bu-1', 'dl-banh-uot-long-ga-trang', 'https://www.tiktok.com/@dalatangi/video/731005', '@dalatangi (TikTok)', FALSE),
    ('rev-dl-md-1', 'dl-tiem-nuong-mo-do', 'https://www.youtube.com/watch?v=dlmd006', 'Ghiền Đà Lạt (YouTube)', FALSE),
    ('rev-dl-hxh-1', 'dl-ho-xuan-huong', 'https://www.tiktok.com/@checkindalat/video/731007', '@checkindalat (TikTok)', FALSE),
    ('rev-dl-vh-1', 'dl-vuon-hoa-thanh-pho', 'https://www.youtube.com/watch?v=dlvh008', 'Vivu Lâm Đồng (YouTube)', FALSE),
    ('rev-dl-tv-1', 'dl-thien-vien-truc-lam', 'https://www.tiktok.com/@checkindalat/video/731009', '@checkindalat (TikTok)', FALSE),
    ('rev-dl-bd-1', 'dl-dinh-bao-dai-iii', 'https://www.youtube.com/watch?v=dlbd010', 'Lịch Sử Đà Lạt (YouTube)', FALSE),
    ('rev-dl-qt-1', 'dl-quang-truong-lam-vien', 'https://www.tiktok.com/@checkindalat/video/731011', '@checkindalat (TikTok)', FALSE),
    ('rev-dl-dc-1', 'dl-doi-che-cau-dat', 'https://www.youtube.com/watch?v=dldc012', 'Săn Mây Đà Lạt (YouTube)', FALSE),
    ('rev-dl-tmt-1', 'dl-tu-mo-to-cafe', 'https://www.tiktok.com/@cafedalat/video/731013', '@cafedalat (TikTok)', FALSE),
    ('rev-dl-ac-1', 'dl-an-cafe', 'https://www.tiktok.com/@cafedalat/video/731014', '@cafedalat (TikTok)', FALSE),
    ('rev-dl-lc-1', 'dl-lung-chung-cafe', 'https://www.youtube.com/watch?v=dllc015', 'Mê Cà Phê (YouTube)', FALSE),
    ('rev-dl-hz-1', 'dl-horizon-coffee', 'https://www.tiktok.com/@cafedalat/video/731016', '@cafedalat (TikTok)', FALSE),
    ('rev-dl-pn-1', 'dl-hostel-pho-nui', 'https://www.youtube.com/watch?v=dlpn017', 'Phượt Tiết Kiệm (YouTube)', FALSE),
    ('rev-dl-tx-1', 'dl-homestay-thong-xanh', 'https://www.tiktok.com/@staydalat/video/731018', '@staydalat (TikTok)', FALSE),
    ('rev-dl-tl-1', 'dl-resort-ho-tuyen-lam', 'https://www.youtube.com/watch?v=dltl019', 'Nghỉ Dưỡng Đà Lạt (YouTube)', FALSE),
    ('rev-dl-ct-1', 'dl-cap-treo-robin', 'https://www.tiktok.com/@checkindalat/video/731020', '@checkindalat (TikTok)', FALSE),
    ('rev-dl-ty-1', 'dl-thung-lung-tinh-yeu', 'https://www.youtube.com/watch?v=dlty021', 'Vivu Lâm Đồng (YouTube)', FALSE),
    ('rev-dl-cv-1', 'dl-cheo-veo-cafe', 'https://www.tiktok.com/@cafedalat/video/731022', '@cafedalat (TikTok)', FALSE)
ON CONFLICT (review_id) DO NOTHING;

INSERT INTO review_chunks (
    chunk_id,
    review_id,
    place_id,
    chunk_index,
    cleaned_text,
    content_hash,
    highlight_food,
    cost_tip,
    experience_note,
    is_verified
)
VALUES
    (
        'chk-dl-bm-1', 'rev-dl-bm-1', 'dl-banh-mi-xiu-mai-bh', 0,
        'Chén xíu mại nóng hổi ăn kèm bánh mì giòn và da heo giòn rụm rất hợp trời se lạnh.',
        'bm-bh-01',
        'Bánh mì xíu mại chén, sữa đậu nành nóng',
        'Một phần đầy đủ khoảng 25.000–35.000 VND, đi trước 8h sáng đỡ phải chờ.',
        'Quán bình dân lên món nhanh, ngồi vỉa hè ấm cúng.',
        FALSE
    ),
    (
        'chk-dl-bm-2', 'rev-dl-bm-2', 'dl-banh-mi-xiu-mai-bh', 1,
        'Nước dùng xíu mại thanh nhẹ, thêm chút sa tế là vừa miệng cho bữa sáng tiết kiệm.',
        'bm-bh-02',
        'Xíu mại chén kèm chả lụa',
        'Gọi thêm sữa đậu nành chỉ khoảng 10.000 VND.',
        NULL,
        FALSE
    ),
    (
        'chk-dl-lg-1', 'rev-dl-lg-1', 'dl-lau-ga-la-e-tao-ngo', 0,
        'Nồi lẩu gà lá é thơm mùi sả và ớt xiêm xanh, thịt gà ta chắc vừa ăn cho 2 người.',
        'lg-tn-01',
        'Lẩu gà lá é, măng tươi và bún',
        'Nồi nhỏ khoảng 250.000–300.000 VND chia 2 người rất vừa.',
        'Buổi tối khá đông, nên đi sớm trước 18h30.',
        FALSE
    ),
    (
        'chk-dl-cn-1', 'rev-dl-cn-1', 'dl-com-nieu-nhu-ngoc', 0,
        'Cơm niêu dẻo thơm, các món kho tộ và canh chua nêm vừa vị, phù hợp đi nhóm hoặc gia đình.',
        'cn-nn-01',
        'Cơm niêu cá bống kho tộ, canh chua Atiso',
        'Chi phí trung bình 180.000–250.000 VND/người khi gọi theo mâm.',
        'Không gian rộng rãi, phục vụ lịch sự và sạch sẽ.',
        FALSE
    ),
    (
        'chk-dl-nn-1', 'rev-dl-nn-1', 'dl-nem-nuong-ba-hung', 0,
        'Nem nướng thơm, đồ cuốn tươi và nước chấm đậu phộng béo ngậy đặc trưng.',
        'nn-bh-01',
        'Nem nướng cuốn bánh tráng giòn',
        'Một phần khoảng 50.000–60.000 VND đã no bụng.',
        'Quán có chỗ ngồi trong nhà thoáng mát.',
        FALSE
    ),
    (
        'chk-dl-bu-1', 'rev-dl-bu-1', 'dl-banh-uot-long-ga-trang', 0,
        'Bánh ướt mềm mịn ăn với thịt gà xé, lòng gà và nước mắm chua ngọt.',
        'bu-tr-01',
        'Bánh ướt lòng gà, trứng non',
        'Giá tham khảo 45.000–65.000 VND/tô.',
        'Phù hợp bữa trưa nhẹ, ít ngấy.',
        FALSE
    ),
    (
        'chk-dl-md-1', 'rev-dl-md-1', 'dl-tiem-nuong-mo-do', 0,
        'Đồ nướng tẩm ướp đậm vị, ngồi bàn ngoài trời ngắm thung lũng đèn buổi tối.',
        'md-01',
        'Set nướng bò tảng, sườn nướng thảo mộc',
        'Nên đặt combo 2–4 người khoảng 250.000–350.000 VND/người để tối ưu chi phí.',
        'Có áo khoác mỏng hoặc đặt bàn sớm để có góc nhìn thoáng.',
        FALSE
    ),
    (
        'chk-dl-hxh-1', 'rev-dl-hxh-1', 'dl-ho-xuan-huong', 0,
        'Đường dạo quanh hồ thoáng mát, đẹp nhất vào sáng sớm hoặc lúc hoàng hôn.',
        'hxh-01',
        NULL,
        'Tham quan dạo bộ hoàn toàn miễn phí.',
        'Dễ kết hợp đi bộ quanh trung tâm, không cần di chuyển xa.',
        FALSE
    ),
    (
        'chk-dl-vh-1', 'rev-dl-vh-1', 'dl-vuon-hoa-thanh-pho', 0,
        'Nhiều khu hoa theo mùa được chăm sóc kỹ, lối đi bằng phẳng dễ dạo chơi.',
        'vh-01',
        NULL,
        'Vé vào cổng tham khảo khoảng 100.000 VND/người lớn.',
        'Nên đi buổi sáng để ánh sáng đẹp và ít nắng gắt.',
        FALSE
    ),
    (
        'chk-dl-tv-1', 'rev-dl-tv-1', 'dl-thien-vien-truc-lam', 0,
        'Không gian yên tĩnh giữa rừng thông, nhìn xuống hồ Tuyền Lâm rất thư thái.',
        'tv-01',
        NULL,
        'Vào cửa miễn phí; nếu gửi xe máy tốn phí nhỏ tại cổng.',
        'Giữ trang phục lịch sự và đi chậm rãi tận hưởng không khí mát.',
        FALSE
    ),
    (
        'chk-dl-bd-1', 'rev-dl-bd-1', 'dl-dinh-bao-dai-iii', 0,
        'Kiến trúc cổ điển còn giữ nhiều hiện vật nguyên bản và khuôn viên nhiều cây xanh.',
        'bd-01',
        NULL,
        'Vé tham quan khoảng 40.000 VND/người.',
        'Tham quan nhẹ nhàng khoảng 1 giờ, nhiều góc chụp kiến trúc xưa.',
        FALSE
    ),
    (
        'chk-dl-qt-1', 'rev-dl-qt-1', 'dl-quang-truong-lam-vien', 0,
        'Biểu tượng nụ hoa atiso và hoa dã quỳ ngay trung tâm, dễ ghé buổi sáng hoặc chiều.',
        'qt-01',
        NULL,
        'Khu vực công cộng miễn phí vé vào.',
        'Cuối tuần chiều tối khá đông vui, thuận tiện đi bộ sang Hồ Xuân Hương.',
        FALSE
    ),
    (
        'chk-dl-dc-1', 'rev-dl-dc-1', 'dl-doi-che-cau-dat', 0,
        'Đồi chè xanh trải dài, sáng sớm có sương và gió mát rất dễ chịu.',
        'dc-01',
        'Trà ô long nóng tại khu dừng chân',
        'Khu tham quan cơ bản miễn phí hoặc vé khu check-in khoảng 70.000–120.000 VND.',
        'Cách trung tâm khá xa nên gộp chung một buổi sáng.',
        FALSE
    ),
    (
        'chk-dl-tmt-1', 'rev-dl-tmt-1', 'dl-tu-mo-to-cafe', 0,
        'Nhà kính trồng cúc họa mi và góc nhìn xuống thung lũng đèn rất được yêu thích.',
        'tmt-01',
        'Trà hoa cúc, cà phê sữa đá',
        'Đồ uống khoảng 55.000–85.000 VND/món.',
        'Nên đến tầm 15h30–16h30 để kịp ánh nắng chiều.',
        FALSE
    ),
    (
        'chk-dl-ac-1', 'rev-dl-ac-1', 'dl-an-cafe', 0,
        'Quán gỗ nhiều cây xanh ngay gần trung tâm, ngồi đọc sách hoặc nghỉ chân rất tiện.',
        'ac-01',
        'Cà phê pha phin, trà gừng ấm',
        'Giá đồ uống bình dân khoảng 35.000–60.000 VND.',
        'Không gian yên bình, không phải đi xa trung tâm.',
        FALSE
    ),
    (
        'chk-dl-lc-1', 'rev-dl-lc-1', 'dl-lung-chung-cafe', 0,
        'Quán nhỏ nép dưới thung lũng yên tĩnh, hợp ngồi thư giãn tránh ồn ào.',
        'lc-01',
        'Trà đào cam sả, cacao nóng',
        'Khoảng 50.000–80.000 VND/ly.',
        'Đoạn dốc xuống quán hơi hẹp, đi bộ chậm cẩn thận.',
        FALSE
    ),
    (
        'chk-dl-hz-1', 'rev-dl-hz-1', 'dl-horizon-coffee', 0,
        'Ban công cao ngắm toàn cảnh đồi thông nhiều tầng, không gian rộng và thoáng.',
        'hz-01',
        'Cold brew cam, bánh ngọt tiramisu',
        'Nước và bánh khoảng 80.000–130.000 VND.',
        'Góc ngồi ngoài trời đẹp nhưng gió lạnh vào chiều muộn.',
        FALSE
    ),
    (
        'chk-dl-pn-1', 'rev-dl-pn-1', 'dl-hostel-pho-nui', 0,
        'Vị trí ngay trung tâm giúp tiết kiệm chi phí di chuyển ra chợ và hồ.',
        'pn-01',
        NULL,
        'Phòng tiêu chuẩn khoảng 220.000–350.000 VND/đêm nếu đặt sớm.',
        'Phù hợp nghỉ ngơi cơ bản, sạch gọn cho lịch trình tiết kiệm.',
        FALSE
    ),
    (
        'chk-dl-tx-1', 'rev-dl-tx-1', 'dl-homestay-thong-xanh', 0,
        'Phòng gỗ ấm áp, ban công thoáng và yên tĩnh hơn khu vực chợ đêm.',
        'tx-01',
        NULL,
        'Giá phòng tham khảo 450.000–700.000 VND/đêm.',
        'Chủ nhà thân thiện, có chỗ đậu xe thuận tiện.',
        FALSE
    ),
    (
        'chk-dl-tl-1', 'rev-dl-tl-1', 'dl-resort-ho-tuyen-lam', 0,
        'Khu nghỉ dưỡng tách biệt giữa rừng thông ven hồ, tiện nghi đầy đủ và rất yên tĩnh.',
        'tl-01',
        'Buffet sáng nhiều món nóng địa phương',
        'Chi phí tham khảo 1.400.000–2.200.000 VND/đêm tùy mùa.',
        'Phù hợp nghỉ dưỡng thư giãn hoàn toàn, di chuyển xe riêng tiện nhất.',
        FALSE
    ),
    (
        'chk-dl-ct-1', 'rev-dl-ct-1', 'dl-cap-treo-robin', 0,
        'Ngắm toàn cảnh rừng thông từ trên cao nối thẳng đồi Robin sang Thiền Viện Trúc Lâm.',
        'ct-01',
        NULL,
        'Vé cáp treo tham khảo 100.000–150.000 VND tùy khứ hồi hay một chiều.',
        'Tiết kiệm sức đi bộ leo dốc, tầm nhìn rộng rất thư giãn.',
        FALSE
    ),
    (
        'chk-dl-ty-1', 'rev-dl-ty-1', 'dl-thung-lung-tinh-yeu', 0,
        'Khuôn viên rộng có xe điện nội khu, hồ nước và nhiều tiểu cảnh để đi thong thả.',
        'ty-01',
        NULL,
        'Vé trọn gói kèm xe điện tham khảo 220.000–280.000 VND.',
        'Phù hợp đi cùng gia đình hoặc muốn tham quan ít phải leo bộ.',
        FALSE
    ),
    (
        'chk-dl-cv-1', 'rev-dl-cv-1', 'dl-cheo-veo-cafe', 0,
        'View đồi thông yên tĩnh, nhiều góc ngồi thư giãn ngắm mây chiều.',
        'cv-01',
        'Trà trái cây nhiệt đới, cà phê kem',
        'Khoảng 75.000–120.000 VND/ly.',
        'Hợp ngồi nghỉ ngơi buổi chiều chậm rãi.',
        FALSE
    )
ON CONFLICT (chunk_id) DO NOTHING;
