use axum::body::Body;
use axum::http::{Request, StatusCode};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

async fn setup_test_pool() -> sqlx::PgPool {
    backend::connect_and_migrate(5)
        .await
        .expect("connect to PostgreSQL + PostGIS and run migrations")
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
        assert!(item.get("review").is_none());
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

    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(test_dest)
        .execute(&pool)
        .await
        .expect("cleanup old fixture");

    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Test City', 'Test Province', ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography)",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert test destination");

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
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;

    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(test_dest)
        .execute(&pool)
        .await
        .expect("cleanup test fixture");

    assert_eq!(status, StatusCode::OK);
    // Literal Place costs: food (40_000 + 35_000 = 75_000) + tickets (25_000) + lodging (300_000) = 400_000
    // plus server-computed movement estimates between DB coordinates.
    let items = body["days"][0]["items"].as_array().unwrap();
    assert_eq!(items.len(), 4);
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
    assert_eq!(body["days"][0]["cost_breakdown"]["lodging"], 300_000);
    assert_eq!(body["days"][0]["cost_breakdown"]["movement"], movement_sum);
    assert_eq!(body["days"][0]["day_est_cost"], 400_000 + movement_sum);
    assert_eq!(body["total_est_cost"], 400_000 + movement_sum);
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
    assert!(
        comfort_tiers.iter().all(|tier| tier != "saving"),
        "comfort should avoid saving-tier places when comfort/moderate options exist: {comfort_tiers:?}"
    );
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
            "days": 1,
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
            "days": 1,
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
