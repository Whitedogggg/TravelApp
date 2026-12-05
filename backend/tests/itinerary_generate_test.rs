use axum::body::Body;
use axum::http::{Request, StatusCode};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

/// User-facing backend notes are Vietnamese, without English domain terms or wire values.
fn assert_vietnamese_note(note: &str) {
    for term in [
        "Place",
        "Destination",
        "Itinerary",
        "DB",
        "unverified",
        "verified",
    ] {
        assert!(!note.contains(term), "note leaks {term:?}: {note}");
    }
}

async fn setup_test_pool() -> sqlx::PgPool {
    backend::connect_and_migrate(5)
        .await
        .expect("connect to PostgreSQL + PostGIS and run migrations")
}

async fn reset_test_destination(pool: &sqlx::PgPool, destination_id: &str, name: &str) {
    cleanup_test_destination(pool, destination_id).await;
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, $2, 'Test Province', ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography)",
    )
    .bind(destination_id)
    .bind(name)
    .execute(pool)
    .await
    .expect("insert test destination");
}

async fn cleanup_test_destination(pool: &sqlx::PgPool, destination_id: &str) {
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(destination_id)
        .execute(pool)
        .await
        .expect("cleanup test destination");
}

async fn post_generate(app: axum::Router, payload: Value) -> (StatusCode, Value) {
    let response = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/api/itineraries/generate")
                .header("content-type", "application/json")
                .body(Body::from(payload.to_string()))
                .expect("build request"),
        )
        .await
        .expect("execute request");

    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("read body")
        .to_bytes();
    let body: Value = serde_json::from_slice(&bytes).expect("parse JSON");
    (status, body)
}

#[tokio::test]
async fn post_generate_returns_grounded_day_by_day_itinerary_for_da_lat() {
    let pool = setup_test_pool().await;
    let app = backend::build_router(pool.clone());

    let (status, body) = post_generate(
        app,
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "travelers": 1,
            "budget_mode": "saving",
            "preferences": ["good_food"]
        }),
    )
    .await;

    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["destination_id"], "da-lat");
    assert_eq!(body["destination_name"], "Đà Lạt");
    assert_eq!(body["days_count"], 1);
    assert_eq!(body["budget_mode"], "saving");
    assert_eq!(body["currency"], "VND");
    assert_eq!(body["est_cost_is_estimate"], true);
    assert!(
        body["cost_label"]
            .as_str()
            .is_some_and(|label| label.contains("ước tính") || label.contains("Ước tính")),
        "expected explicit estimate disclaimer label, got {:?}",
        body["cost_label"]
    );
    assert_vietnamese_note(body["cost_label"].as_str().unwrap());
    assert!(body.get("reviews").is_none());

    let days = body["days"].as_array().expect("days array");
    assert_eq!(days.len(), 1);
    assert_eq!(days[0]["day_number"], 1);

    let items = days[0]["items"].as_array().expect("day items array");
    assert!(!items.is_empty(), "expected at least one Place in day 1");

    let mut recomputed_food: i64 = 0;
    let mut recomputed_tickets: i64 = 0;
    let mut recomputed_movement: i64 = 0;
    let mut recomputed_lodging: i64 = 0;
    for (idx, item) in items.iter().enumerate() {
        let place_id = item["place_id"].as_str().expect("place_id string");
        let db_row: (String, String, String, i64, i64, i64, i32, f64, f64) = sqlx::query_as(
            "SELECT name, place_type, budget_tier, est_cost, price_min, price_max, avg_duration_mins, \
             ST_Y(coords::geometry) AS lat, ST_X(coords::geometry) AS lng \
             FROM places WHERE place_id = $1 AND destination_id = 'da-lat'",
        )
        .bind(place_id)
        .fetch_one(&pool)
        .await
        .expect("returned place_id must exist in DB for destination");

        assert_eq!(item["order"].as_u64(), Some((idx + 1) as u64));
        assert_eq!(item["name"], db_row.0);
        assert_eq!(item["place_type"], db_row.1);
        assert_eq!(item["budget_tier"], db_row.2);
        assert_eq!(item["est_cost"].as_i64(), Some(db_row.3));
        assert_eq!(item["price_min"].as_i64(), Some(db_row.4));
        assert_eq!(item["price_max"].as_i64(), Some(db_row.5));
        assert_eq!(item["avg_duration_mins"].as_i64(), Some(db_row.6 as i64));
        assert!((item["lat"].as_f64().unwrap() - db_row.7).abs() < 1e-6);
        assert!((item["lng"].as_f64().unwrap() - db_row.8).abs() < 1e-6);

        let movement_cost = item["movement_est_cost"]
            .as_i64()
            .expect("movement_est_cost");
        assert!(movement_cost >= 0);
        recomputed_movement += movement_cost;

        match db_row.1.as_str() {
            "eating" | "cafe" => recomputed_food += db_row.3,
            "sightseeing" => recomputed_tickets += db_row.3,
            "lodging" => recomputed_lodging += db_row.3,
            other => panic!("unexpected place_type {other}"),
        }
    }

    let recomputed_day_cost =
        recomputed_food + recomputed_tickets + recomputed_movement + recomputed_lodging;
    assert_eq!(
        days[0]["cost_breakdown"]["food"].as_i64(),
        Some(recomputed_food)
    );
    assert_eq!(
        days[0]["cost_breakdown"]["tickets"].as_i64(),
        Some(recomputed_tickets)
    );
    assert_eq!(
        days[0]["cost_breakdown"]["movement"].as_i64(),
        Some(recomputed_movement)
    );
    assert_eq!(
        days[0]["cost_breakdown"]["lodging"].as_i64(),
        Some(recomputed_lodging)
    );
    assert_eq!(days[0]["day_est_cost"].as_i64(), Some(recomputed_day_cost));

    assert_eq!(body["cost_breakdown"], days[0]["cost_breakdown"]);
    assert_eq!(body["total_est_cost"].as_i64(), Some(recomputed_day_cost));
}

#[tokio::test]
async fn post_generate_recomputes_literal_est_cost_without_duplicating_day_place() {
    let pool = setup_test_pool().await;
    let test_dest = "test-cost-slice";
    reset_test_destination(&pool, test_dest, "Test City").await;

    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ('t-sight', $1, 'Sight One', 'sightseeing', 'saving', 25000, 60, ST_SetSRID(ST_MakePoint(108.01, 12.01), 4326)::geography, '{}'), \
         ('t-eat', $1, 'Eat One', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.02, 12.02), 4326)::geography, '{}'), \
         ('t-cafe', $1, 'Cafe One', 'cafe', 'saving', 35000, 45, ST_SetSRID(ST_MakePoint(108.03, 12.03), 4326)::geography, '{}'), \
         ('t-lodge', $1, 'Lodge One', 'lodging', 'saving', 300000, 480, ST_SetSRID(ST_MakePoint(108.04, 12.04), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert test places");

    let app = backend::build_router(pool.clone());
    let (status, body) = post_generate(
        app,
        json!({
            "destination_id": test_dest,
            "days": 1,
            "travelers": 1,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(status, StatusCode::OK);
    // Literal Place costs for 1 Traveler: food (40_000 + 35_000 = 75_000) + tickets (25_000) = 100_000;
    // a 1-day trip stays no night, so no lodging. Plus server-computed movement between DB coordinates.
    let items = body["days"][0]["items"].as_array().unwrap();
    assert_eq!(items.len(), 3);
    let movement_sum: i64 = items
        .iter()
        .map(|item| item["movement_est_cost"].as_i64().unwrap())
        .sum();
    assert!(
        movement_sum > 0,
        "expected non-zero movement across distinct stops"
    );
    assert_eq!(body["days"][0]["cost_breakdown"]["food"], 75_000);
    assert_eq!(body["days"][0]["cost_breakdown"]["tickets"], 25_000);
    assert_eq!(body["days"][0]["cost_breakdown"]["lodging"], 0);
    assert_eq!(body["days"][0]["cost_breakdown"]["movement"], movement_sum);
    assert_eq!(body["days"][0]["day_est_cost"], 100_000 + movement_sum);
    assert_eq!(body["total_est_cost"], 100_000 + movement_sum);
}

#[tokio::test]
async fn post_generate_rejects_invalid_inputs_and_unknown_destination() {
    let pool = setup_test_pool().await;

    let (status_zero_days, _) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 0,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;
    assert_eq!(status_zero_days, StatusCode::BAD_REQUEST);

    let (status_too_many_days, _) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 15,
            "budget_mode": "comfort",
            "preferences": []
        }),
    )
    .await;
    assert_eq!(status_too_many_days, StatusCode::BAD_REQUEST);

    let (status_unknown_dest, _) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "unknown-destination",
            "days": 2,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;
    assert_eq!(status_unknown_dest, StatusCode::NOT_FOUND);

    let invalid_mode_resp = backend::build_router(pool)
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/api/itineraries/generate")
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"destination_id":"da-lat","days":2,"budget_mode":"luxury","preferences":[]}"#,
                ))
                .expect("build request"),
        )
        .await
        .expect("execute request");
    assert_eq!(invalid_mode_resp.status(), StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn post_generate_supports_multi_day_and_materially_different_saving_vs_comfort_modes() {
    let pool = setup_test_pool().await;

    let (saving_status, saving_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 2,
            "budget_mode": "saving",
            "preferences": ["good_food", "nice_views"]
        }),
    )
    .await;
    assert_eq!(saving_status, StatusCode::OK);
    assert_eq!(saving_body["days"].as_array().unwrap().len(), 2);

    let (comfort_status, comfort_body) = post_generate(
        backend::build_router(pool),
        json!({
            "destination_id": "da-lat",
            "days": 2,
            "budget_mode": "comfort",
            "preferences": ["good_food", "nice_views"]
        }),
    )
    .await;
    assert_eq!(comfort_status, StatusCode::OK);
    assert_eq!(comfort_body["days"].as_array().unwrap().len(), 2);

    let collect_place_ids = |body: &Value| -> std::collections::HashSet<String> {
        body["days"]
            .as_array()
            .unwrap()
            .iter()
            .flat_map(|day| day["items"].as_array().unwrap().iter())
            .map(|item| item["place_id"].as_str().unwrap().to_string())
            .collect()
    };
    let collect_tiers = |body: &Value| -> Vec<String> {
        body["days"]
            .as_array()
            .unwrap()
            .iter()
            .flat_map(|day| day["items"].as_array().unwrap().iter())
            .map(|item| item["budget_tier"].as_str().unwrap().to_string())
            .collect()
    };

    let saving_ids = collect_place_ids(&saving_body);
    let comfort_ids = collect_place_ids(&comfort_body);
    assert_ne!(
        saving_ids, comfort_ids,
        "saving and comfort must pick different places"
    );

    let saving_tiers = collect_tiers(&saving_body);
    assert!(
        saving_tiers.iter().all(|tier| tier != "comfort"),
        "saving should avoid comfort-tier places when saving/moderate options exist: {saving_tiers:?}"
    );
    let comfort_tiers = collect_tiers(&comfort_body);
    // Only lodging is tier-filtered: once Đà Lạt's 3 comfort/moderate eating Places are used,
    // the 4th meal of a 2-day comfort trip may be a saving-tier one, but nothing else is.
    let comfort_items: Vec<&Value> = comfort_body["days"]
        .as_array()
        .unwrap()
        .iter()
        .flat_map(|day| day["items"].as_array().unwrap().iter())
        .collect();
    let upscale_meals = comfort_items
        .iter()
        .filter(|i| i["place_type"] == "eating" && i["budget_tier"] != "saving")
        .count();
    for item in comfort_items
        .iter()
        .filter(|i| i["budget_tier"] == "saving")
    {
        assert!(
            item["place_type"] == "eating" && upscale_meals == 3,
            "comfort should avoid saving-tier places when comfort/moderate options exist: {comfort_tiers:?}"
        );
    }
    assert!(
        comfort_tiers.iter().any(|tier| tier == "comfort"),
        "comfort must include comfort-tier places: {comfort_tiers:?}"
    );

    let saving_breakdown = &saving_body["cost_breakdown"];
    let comfort_breakdown = &comfort_body["cost_breakdown"];
    assert!(
        comfort_breakdown["food"].as_i64().unwrap() > saving_breakdown["food"].as_i64().unwrap()
    );
    assert!(
        comfort_breakdown["tickets"].as_i64().unwrap()
            > saving_breakdown["tickets"].as_i64().unwrap()
    );
    assert!(
        comfort_breakdown["movement"].as_i64().unwrap()
            > saving_breakdown["movement"].as_i64().unwrap()
    );
    assert!(
        comfort_breakdown["lodging"].as_i64().unwrap()
            > saving_breakdown["lodging"].as_i64().unwrap()
    );

    let saving_total = saving_body["total_est_cost"].as_i64().unwrap();
    let comfort_total = comfort_body["total_est_cost"].as_i64().unwrap();
    assert!(
        comfort_total > saving_total * 2,
        "expected comfort total ({comfort_total}) materially higher than saving total ({saving_total})"
    );
}

#[tokio::test]
async fn post_generate_keeps_preferences_separate_and_does_not_conflate_budget_tier_with_mode() {
    let pool = setup_test_pool().await;

    let (lodge_pref_status, lodge_pref_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 2,
            "budget_mode": "saving",
            "preferences": ["lodging_quality", "rest"]
        }),
    )
    .await;
    assert_eq!(lodge_pref_status, StatusCode::OK);
    assert_eq!(lodge_pref_body["budget_mode"], "saving");

    let (views_pref_status, views_pref_body) = post_generate(
        backend::build_router(pool),
        json!({
            "destination_id": "da-lat",
            "days": 2,
            "budget_mode": "saving",
            "preferences": ["nice_views", "less_travel"]
        }),
    )
    .await;
    assert_eq!(views_pref_status, StatusCode::OK);
    assert_eq!(views_pref_body["budget_mode"], "saving");

    let lodge_items = lodge_pref_body["days"][0]["items"].as_array().unwrap();
    let views_items = views_pref_body["days"][0]["items"].as_array().unwrap();
    let lodge_ids: Vec<&str> = lodge_items
        .iter()
        .map(|item| item["place_id"].as_str().unwrap())
        .collect();
    let views_ids: Vec<&str> = views_items
        .iter()
        .map(|item| item["place_id"].as_str().unwrap())
        .collect();
    assert_ne!(
        lodge_ids, views_ids,
        "changing preferences within the same BudgetMode must change selected/ordered places"
    );

    // BudgetMode=saving with lodging_quality can choose a moderate Place (Homestay Thông Xanh)
    // while keeping its BudgetTier='moderate' distinct from BudgetMode='saving'.
    let lodging_item = lodge_items
        .iter()
        .find(|item| item["place_type"] == "lodging")
        .expect("lodging item");
    assert_eq!(lodging_item["budget_tier"], "moderate");
    assert_eq!(lodge_pref_body["budget_mode"], "saving");
}

#[tokio::test]
async fn post_generate_attaches_grounded_review_summary_with_sources_for_da_lat() {
    let pool = setup_test_pool().await;
    let app = backend::build_router(pool.clone());

    let (status, body) = post_generate(
        app,
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "travelers": 1,
            "budget_mode": "saving",
            "preferences": ["good_food"]
        }),
    )
    .await;

    assert_eq!(status, StatusCode::OK);
    let items = body["days"][0]["items"].as_array().expect("day 1 items");
    assert!(!items.is_empty());

    let mut saw_food_highlight = false;
    let mut saw_cost_tip = false;
    let mut saw_experience = false;

    for item in items {
        let place_id = item["place_id"].as_str().expect("place_id");
        let review_summary = item["review_summary"]
            .as_object()
            .expect("da-lat Place should have pre-indexed review_summary");

        assert!(
            !review_summary["summary"].as_str().unwrap_or("").is_empty(),
            "expected non-empty Review summary for {place_id}"
        );
        assert!(
            review_summary["chunk_count"].as_u64().unwrap_or(0) >= 1,
            "expected at least 1 ReviewChunk for {place_id}"
        );
        assert!(
            matches!(
                review_summary["verification_status"].as_str(),
                Some("verified" | "unverified")
            ),
            "expected valid verification_status for {place_id}"
        );

        let sources = review_summary["sources"]
            .as_array()
            .expect("review sources array");
        assert!(
            !sources.is_empty(),
            "expected source attribution for {place_id}"
        );

        let db_sources: Vec<(String, String)> =
            sqlx::query_as("SELECT source_url, attribution FROM reviews WHERE place_id = $1")
                .bind(place_id)
                .fetch_all(&pool)
                .await
                .expect("fetch DB review sources");

        for src in sources {
            let url = src["source_url"].as_str().expect("source_url");
            let attr = src["attribution"].as_str().expect("attribution");
            assert!(
                db_sources
                    .iter()
                    .any(|(db_url, db_attr)| db_url == url && db_attr == attr),
                "source ({url}, {attr}) for {place_id} must exist in DB reviews"
            );
        }

        if let Some(foods) = review_summary
            .get("highlighted_foods")
            .and_then(Value::as_array)
            && !foods.is_empty()
        {
            saw_food_highlight = true;
        }
        if let Some(tips) = review_summary.get("cost_tips").and_then(Value::as_array)
            && !tips.is_empty()
        {
            saw_cost_tip = true;
        }
        if let Some(notes) = review_summary
            .get("experience_notes")
            .and_then(Value::as_array)
            && !notes.is_empty()
        {
            saw_experience = true;
        }
    }

    assert!(
        saw_food_highlight,
        "expected highlighted_foods in da-lat itinerary"
    );
    assert!(saw_cost_tip, "expected cost_tips in da-lat itinerary");
    assert!(
        saw_experience,
        "expected experience_notes in da-lat itinerary"
    );
}

#[tokio::test]
async fn post_generate_cleans_and_deduplicates_review_chunks_and_sources() {
    let pool = setup_test_pool().await;
    let test_dest = "test-review-dedup";
    reset_test_destination(&pool, test_dest, "Test Dedup City").await;

    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ('trd-eat', $1, 'Quán Bánh Căn', 'eating', 'saving', 30000, 40, ST_SetSRID(ST_MakePoint(108.01, 12.01), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert test place");

    sqlx::query(
        "INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified) VALUES \
         ('rev-trd-1', 'trd-eat', 'https://www.tiktok.com/@creator/video/1', '@creator #1 (TikTok)', TRUE), \
         ('rev-trd-2', 'trd-eat', 'https://www.tiktok.com/@creator/video/1/', '@creator #1 (TikTok)', TRUE), \
         ('rev-trd-3', 'trd-eat', 'https://www.youtube.com/watch?v=abc', 'Kênh A (YouTube)', TRUE)",
    )
    .execute(&pool)
    .await
    .expect("insert test reviews");

    sqlx::query(
        "INSERT INTO review_chunks (chunk_id, review_id, place_id, chunk_index, cleaned_text, content_hash, highlight_food, cost_tip, experience_note, is_verified) VALUES \
         ('chk-trd-1', 'rev-trd-1', 'trd-eat', 0, E'  Top #1 bánh căn nóng\\n\\ngiòn.   #dalat #food  ', 'h1', '  Bánh căn trứng cút #ngon ', ' Khoảng 30.000 VND ', ' Ngồi quầy ấm ', TRUE), \
         ('chk-trd-2', 'rev-trd-2', 'trd-eat', 1, 'TOP #1 BÁNH CĂN NÓNG GIÒN. #review', 'h2', 'Bánh căn trứng cút', 'Khoảng 30.000 VND', NULL, TRUE), \
         ('chk-trd-3', 'rev-trd-3', 'trd-eat', 2, 'Quán mở từ 7h sáng, nước chấm vừa vị.', 'h3', 'Bánh căn trứng cút', 'Đi trước 8h để không phải đợi', NULL, TRUE)",
    )
    .execute(&pool)
    .await
    .expect("insert test review chunks");

    let app = backend::build_router(pool.clone());
    let (status, body) = post_generate(
        app,
        json!({
            "destination_id": test_dest,
            "days": 1,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(status, StatusCode::OK);
    let item = &body["days"][0]["items"][0];
    let review_summary = item["review_summary"].as_object().expect("review_summary");

    assert_eq!(review_summary["chunk_count"].as_u64(), Some(2));
    assert_eq!(
        review_summary["summary"].as_str(),
        Some("Top #1 bánh căn nóng giòn. Quán mở từ 7h sáng, nước chấm vừa vị.")
    );
    assert_eq!(
        review_summary["highlighted_foods"],
        json!(["Bánh căn trứng cút"])
    );
    assert_eq!(
        review_summary["cost_tips"],
        json!(["Khoảng 30.000 VND", "Đi trước 8h để không phải đợi"])
    );
    assert_eq!(review_summary["experience_notes"], json!(["Ngồi quầy ấm"]));
    assert_eq!(review_summary["verification_status"], "verified");
    assert_eq!(
        review_summary["sources"],
        json!([
            {
                "source_url": "https://www.tiktok.com/@creator/video/1",
                "attribution": "@creator #1 (TikTok)"
            },
            {
                "source_url": "https://www.youtube.com/watch?v=abc",
                "attribution": "Kênh A (YouTube)"
            }
        ])
    );
}

#[tokio::test]
async fn post_generate_never_invents_review_and_omits_unknowns_or_marks_unverified() {
    let pool = setup_test_pool().await;
    let test_dest = "test-review-honesty";
    reset_test_destination(&pool, test_dest, "Test Honesty City").await;

    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ('trh-no-review', $1, 'Công Viên Mới', 'sightseeing', 'saving', 0, 45, ST_SetSRID(ST_MakePoint(108.01, 12.01), 4326)::geography, '{}'), \
         ('trh-unverified', $1, 'Quán Mới Mở', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.02, 12.02), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert test places");

    sqlx::query(
        "INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified) VALUES \
         ('rev-trh-1', 'trh-unverified', 'https://www.tiktok.com/@guest/video/99', '@guest (TikTok)', FALSE)",
    )
    .execute(&pool)
    .await
    .expect("insert unverified review");

    sqlx::query(
        "INSERT INTO review_chunks (chunk_id, review_id, place_id, chunk_index, cleaned_text, content_hash, highlight_food, cost_tip, experience_note, is_verified) VALUES \
         ('chk-trh-1', 'rev-trh-1', 'trh-unverified', 0, 'Quán mới mở gần hồ.', 'trh-h1', NULL, NULL, 'Chưa rõ giờ mở cửa.', FALSE)",
    )
    .execute(&pool)
    .await
    .expect("insert unverified chunk");

    // Composite FK must reject attaching a ReviewChunk from a different Place.
    let cross_place_insert = sqlx::query(
        "INSERT INTO review_chunks (chunk_id, review_id, place_id, chunk_index, cleaned_text, content_hash, is_verified) VALUES \
         ('chk-trh-cross', 'rev-trh-1', 'trh-no-review', 0, 'Mismatch', 'trh-cross', FALSE)",
    )
    .execute(&pool)
    .await;
    assert!(
        cross_place_insert.is_err(),
        "DB schema must reject attaching a Review from another Place"
    );

    let app = backend::build_router(pool.clone());
    let (status, body) = post_generate(
        app,
        json!({
            "destination_id": test_dest,
            "days": 1,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(status, StatusCode::OK);
    let items = body["days"][0]["items"].as_array().expect("items");

    let no_review_item = items
        .iter()
        .find(|item| item["place_id"] == "trh-no-review")
        .expect("trh-no-review item");
    assert!(
        no_review_item.get("review_summary").is_none(),
        "Place with no DB Review must not have an invented review_summary"
    );

    let unverified_item = items
        .iter()
        .find(|item| item["place_id"] == "trh-unverified")
        .expect("trh-unverified item");
    let unverified_summary = unverified_item["review_summary"]
        .as_object()
        .expect("unverified review_summary");
    assert_eq!(unverified_summary["verification_status"], "unverified");
    assert!(
        unverified_summary.get("highlighted_foods").is_none(),
        "unknown highlighted_foods must be omitted"
    );
    assert!(
        unverified_summary.get("cost_tips").is_none(),
        "unknown cost_tips must be omitted"
    );
    assert_eq!(
        unverified_summary["experience_notes"],
        json!(["Chưa rõ giờ mở cửa."])
    );
}
