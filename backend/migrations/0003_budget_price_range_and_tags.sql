ALTER TABLE places
    ADD COLUMN IF NOT EXISTS price_min BIGINT NOT NULL DEFAULT 0 CHECK (price_min >= 0),
    ADD COLUMN IF NOT EXISTS price_max BIGINT NOT NULL DEFAULT 0 CHECK (price_max >= price_min);

UPDATE places
SET
    price_min = CASE place_id
        WHEN 'dl-banh-mi-xiu-mai-bh' THEN 25000
        WHEN 'dl-lau-ga-la-e-tao-ngo' THEN 120000
        WHEN 'dl-com-nieu-nhu-ngoc' THEN 180000
        WHEN 'dl-nem-nuong-ba-hung' THEN 45000
        WHEN 'dl-banh-uot-long-ga-trang' THEN 40000
        WHEN 'dl-tiem-nuong-mo-do' THEN 250000
        WHEN 'dl-ho-xuan-huong' THEN 0
        WHEN 'dl-vuon-hoa-thanh-pho' THEN 100000
        WHEN 'dl-thien-vien-truc-lam' THEN 0
        WHEN 'dl-dinh-bao-dai-iii' THEN 40000
        WHEN 'dl-quang-truong-lam-vien' THEN 0
        WHEN 'dl-doi-che-cau-dat' THEN 70000
        WHEN 'dl-tu-mo-to-cafe' THEN 55000
        WHEN 'dl-an-cafe' THEN 35000
        WHEN 'dl-lung-chung-cafe' THEN 50000
        WHEN 'dl-horizon-coffee' THEN 80000
        WHEN 'dl-hostel-pho-nui' THEN 220000
        WHEN 'dl-homestay-thong-xanh' THEN 450000
        WHEN 'dl-resort-ho-tuyen-lam' THEN 1400000
        ELSE est_cost
    END,
    price_max = CASE place_id
        WHEN 'dl-banh-mi-xiu-mai-bh' THEN 40000
        WHEN 'dl-lau-ga-la-e-tao-ngo' THEN 200000
        WHEN 'dl-com-nieu-nhu-ngoc' THEN 320000
        WHEN 'dl-nem-nuong-ba-hung' THEN 70000
        WHEN 'dl-banh-uot-long-ga-trang' THEN 65000
        WHEN 'dl-tiem-nuong-mo-do' THEN 420000
        WHEN 'dl-ho-xuan-huong' THEN 0
        WHEN 'dl-vuon-hoa-thanh-pho' THEN 120000
        WHEN 'dl-thien-vien-truc-lam' THEN 0
        WHEN 'dl-dinh-bao-dai-iii' THEN 50000
        WHEN 'dl-quang-truong-lam-vien' THEN 0
        WHEN 'dl-doi-che-cau-dat' THEN 120000
        WHEN 'dl-tu-mo-to-cafe' THEN 85000
        WHEN 'dl-an-cafe' THEN 60000
        WHEN 'dl-lung-chung-cafe' THEN 80000
        WHEN 'dl-horizon-coffee' THEN 130000
        WHEN 'dl-hostel-pho-nui' THEN 350000
        WHEN 'dl-homestay-thong-xanh' THEN 700000
        WHEN 'dl-resort-ho-tuyen-lam' THEN 2200000
        ELSE est_cost
    END,
    tags = CASE place_id
        WHEN 'dl-com-nieu-nhu-ngoc' THEN ARRAY['good_food', 'rest', 'less_travel', 'total_comfort']
        WHEN 'dl-tiem-nuong-mo-do' THEN ARRAY['good_food', 'nice_views', 'total_comfort']
        WHEN 'dl-horizon-coffee' THEN ARRAY['nice_views', 'rest', 'total_comfort']
        WHEN 'dl-homestay-thong-xanh' THEN ARRAY['rest', 'less_travel', 'lodging_quality']
        WHEN 'dl-resort-ho-tuyen-lam' THEN ARRAY['rest', 'nice_views', 'lodging_quality', 'total_comfort']
        WHEN 'dl-hostel-pho-nui' THEN ARRAY['less_travel', 'lodging_quality']
        ELSE tags
    END
WHERE destination_id = 'da-lat';

INSERT INTO places (
    place_id,
    destination_id,
    name,
    place_type,
    budget_tier,
    est_cost,
    price_min,
    price_max,
    avg_duration_mins,
    coords,
    tags
)
VALUES
    (
        'dl-cap-treo-robin',
        'da-lat',
        'Cáp Treo Đồi Robin – Thiền Viện Trúc Lâm',
        'sightseeing',
        'comfort',
        120000,
        100000,
        150000,
        75,
        ST_SetSRID(ST_MakePoint(108.4459, 11.9228), 4326)::geography,
        ARRAY['nice_views', 'rest', 'less_travel', 'total_comfort']
    ),
    (
        'dl-thung-lung-tinh-yeu',
        'da-lat',
        'Thung Lũng Tình Yêu',
        'sightseeing',
        'comfort',
        250000,
        220000,
        280000,
        120,
        ST_SetSRID(ST_MakePoint(108.4494, 11.9765), 4326)::geography,
        ARRAY['nice_views', 'rest', 'total_comfort']
    ),
    (
        'dl-cheo-veo-cafe',
        'da-lat',
        'Cheo Veooo Cafe',
        'cafe',
        'comfort',
        90000,
        75000,
        120000,
        75,
        ST_SetSRID(ST_MakePoint(108.4682, 11.9469), 4326)::geography,
        ARRAY['nice_views', 'rest', 'total_comfort']
    )
ON CONFLICT (place_id) DO NOTHING;
