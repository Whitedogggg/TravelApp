INSERT INTO destinations (destination_id, name, province, center)
VALUES (
    'da-lat',
    'Đà Lạt',
    'Lâm Đồng',
    ST_SetSRID(ST_MakePoint(108.4383, 11.9404), 4326)::geography
)
ON CONFLICT (destination_id) DO NOTHING;

INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags)
VALUES
    -- Eating
    ('dl-banh-mi-xiu-mai-bh', 'da-lat', 'Bánh Mì Xíu Mại Bé Linh', 'eating', 'saving', 30000, 35,
     ST_SetSRID(ST_MakePoint(108.4352, 11.9389), 4326)::geography, ARRAY['good_food', 'local']),
    ('dl-lau-ga-la-e-tao-ngo', 'da-lat', 'Lẩu Gà Lá É Tao Ngộ', 'eating', 'moderate', 150000, 75,
     ST_SetSRID(ST_MakePoint(108.4488, 11.9336), 4326)::geography, ARRAY['good_food', 'warm']),
    ('dl-com-nieu-nhu-ngoc', 'da-lat', 'Cơm Niêu Như Ngọc', 'eating', 'comfort', 240000, 75,
     ST_SetSRID(ST_MakePoint(108.4426, 11.9451), 4326)::geography, ARRAY['good_food', 'rest']),
    ('dl-nem-nuong-ba-hung', 'da-lat', 'Nem Nướng Bà Hùng', 'eating', 'saving', 55000, 45,
     ST_SetSRID(ST_MakePoint(108.4314, 11.9438), 4326)::geography, ARRAY['good_food', 'local']),
    ('dl-banh-uot-long-ga-trang', 'da-lat', 'Bánh Ướt Lòng Gà Trang', 'eating', 'saving', 50000, 40,
     ST_SetSRID(ST_MakePoint(108.4368, 11.9422), 4326)::geography, ARRAY['good_food', 'local']),
    ('dl-tiem-nuong-mo-do', 'da-lat', 'Tiệm Nướng Mơ Đỏ', 'eating', 'comfort', 320000, 90,
     ST_SetSRID(ST_MakePoint(108.4561, 11.9482), 4326)::geography, ARRAY['good_food', 'nice_views']),

    -- Sightseeing
    ('dl-ho-xuan-huong', 'da-lat', 'Hồ Xuân Hương', 'sightseeing', 'saving', 0, 60,
     ST_SetSRID(ST_MakePoint(108.4419, 11.9416), 4326)::geography, ARRAY['nice_views', 'less_travel']),
    ('dl-vuon-hoa-thanh-pho', 'da-lat', 'Vườn Hoa Thành Phố Đà Lạt', 'sightseeing', 'moderate', 100000, 90,
     ST_SetSRID(ST_MakePoint(108.4489, 11.9506), 4326)::geography, ARRAY['nice_views', 'rest']),
    ('dl-thien-vien-truc-lam', 'da-lat', 'Thiền Viện Trúc Lâm', 'sightseeing', 'saving', 0, 75,
     ST_SetSRID(ST_MakePoint(108.4357, 11.9036), 4326)::geography, ARRAY['nice_views', 'rest']),
    ('dl-dinh-bao-dai-iii', 'da-lat', 'Dinh Bảo Đại III', 'sightseeing', 'moderate', 40000, 60,
     ST_SetSRID(ST_MakePoint(108.4294, 11.9306), 4326)::geography, ARRAY['rest', 'less_travel']),
    ('dl-quang-truong-lam-vien', 'da-lat', 'Quảng Trường Lâm Viên', 'sightseeing', 'saving', 0, 45,
     ST_SetSRID(ST_MakePoint(108.4452, 11.9381), 4326)::geography, ARRAY['nice_views', 'less_travel']),
    ('dl-doi-che-cau-dat', 'da-lat', 'Đồi Chè Cầu Đất', 'sightseeing', 'moderate', 90000, 110,
     ST_SetSRID(ST_MakePoint(108.5608, 11.8328), 4326)::geography, ARRAY['nice_views']),

    -- Cafe
    ('dl-tu-mo-to-cafe', 'da-lat', 'Tiệm Cà Phê Túi Mơ To', 'cafe', 'moderate', 65000, 60,
     ST_SetSRID(ST_MakePoint(108.4648, 11.9557), 4326)::geography, ARRAY['nice_views', 'rest']),
    ('dl-an-cafe', 'da-lat', 'An Cafe Đà Lạt', 'cafe', 'saving', 45000, 50,
     ST_SetSRID(ST_MakePoint(108.4366, 11.9435), 4326)::geography, ARRAY['rest', 'less_travel']),
    ('dl-lung-chung-cafe', 'da-lat', 'Lưng Chừng Cafe', 'cafe', 'moderate', 60000, 60,
     ST_SetSRID(ST_MakePoint(108.4272, 11.9261), 4326)::geography, ARRAY['nice_views', 'rest']),
    ('dl-horizon-coffee', 'da-lat', 'Horizon Coffee View Đồi Thông', 'cafe', 'comfort', 95000, 75,
     ST_SetSRID(ST_MakePoint(108.4495, 11.9188), 4326)::geography, ARRAY['nice_views', 'rest']),

    -- Lodging
    ('dl-hostel-pho-nui', 'da-lat', 'Nhà Nghỉ Phố Núi Trung Tâm', 'lodging', 'saving', 280000, 480,
     ST_SetSRID(ST_MakePoint(108.4375, 11.9411), 4326)::geography, ARRAY['less_travel']),
    ('dl-homestay-thong-xanh', 'da-lat', 'Homestay Thông Xanh', 'lodging', 'moderate', 550000, 480,
     ST_SetSRID(ST_MakePoint(108.4472, 11.9445), 4326)::geography, ARRAY['rest']),
    ('dl-resort-ho-tuyen-lam', 'da-lat', 'Khu Nghỉ Dưỡng Hồ Tuyền Lâm', 'lodging', 'comfort', 1650000, 540,
     ST_SetSRID(ST_MakePoint(108.4215, 11.8942), 4326)::geography, ARRAY['rest', 'nice_views'])
ON CONFLICT (place_id) DO NOTHING;
