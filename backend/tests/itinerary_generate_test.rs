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
    assert!(body.get("reviews").is_none());

    let days = body["days"].as_array().expect("days array");
    assert_eq!(days.len(), 1);
    assert_eq!(days[0]["day_number"], 1);

    let items = days[0]["items"].as_array().expect("day items array");
    assert!(!items.is_empty(), "expected at least one Place in day 1");

    let mut recomputed_day_cost: i64 = 0;
    for (idx, item) in items.iter().enumerate() {
        assert!(item.get("review").is_none());
        let place_id = item["place_id"].as_str().expect("place_id string");
        let db_row: (String, String, String, i64, i32, f64, f64) = sqlx::query_as(
            "SELECT name, place_type, budget_tier, est_cost, avg_duration_mins, \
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
        assert_eq!(item["avg_duration_mins"].as_i64(), Some(db_row.4 as i64));
        assert!((item["lat"].as_f64().unwrap() - db_row.5).abs() < 1e-6);
        assert!((item["lng"].as_f64().unwrap() - db_row.6).abs() < 1e-6);

        recomputed_day_cost += db_row.3;
    }

    assert_eq!(days[0]["day_est_cost"].as_i64(), Some(recomputed_day_cost));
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
    // Literal sum: 25_000 + 40_000 + 35_000 + 300_000 = 400_000 (Eat One must not repeat on the same day)
    assert_eq!(body["days"][0]["day_est_cost"], 400_000);
    assert_eq!(body["total_est_cost"], 400_000);
    assert_eq!(body["days"][0]["items"].as_array().unwrap().len(), 4);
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
async fn post_generate_supports_multi_day_and_saving_vs_comfort_modes() {
    let pool = setup_test_pool().await;

    let (saving_status, saving_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 2,
            "budget_mode": "saving",
            "preferences": ["good_food"]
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
            "preferences": ["nice_views", "rest"]
        }),
    )
    .await;
    assert_eq!(comfort_status, StatusCode::OK);
    assert_eq!(comfort_body["days"].as_array().unwrap().len(), 2);

    let saving_total = saving_body["total_est_cost"].as_i64().unwrap();
    let comfort_total = comfort_body["total_est_cost"].as_i64().unwrap();
    assert!(
        comfort_total > saving_total,
        "expected comfort total ({comfort_total}) > saving total ({saving_total})"
    );
}
