use axum::body::Body;
use axum::http::{Request, StatusCode};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

/// Each test uses its own Destination so parallel tests never share rows.
async fn setup_pool_with_destination(dest: &str) -> sqlx::PgPool {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect to PostgreSQL + PostGIS and run migrations");
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(dest)
        .execute(&pool)
        .await
        .expect("cleanup");
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Trip Cost City', 'Test Province', ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography)",
    )
    .bind(dest)
    .execute(&pool)
    .await
    .expect("insert destination");
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ($1 || '-sight-1', $1, 'Sight One', 'sightseeing', 'saving', 25000, 60, ST_SetSRID(ST_MakePoint(108.01, 12.01), 4326)::geography, '{}'), \
         ($1 || '-sight-2', $1, 'Sight Two', 'sightseeing', 'saving', 30000, 60, ST_SetSRID(ST_MakePoint(108.015, 12.015), 4326)::geography, '{}'), \
         ($1 || '-eat-1', $1, 'Eat One', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.02, 12.02), 4326)::geography, '{}'), \
         ($1 || '-eat-2', $1, 'Eat Two', 'eating', 'saving', 45000, 45, ST_SetSRID(ST_MakePoint(108.025, 12.025), 4326)::geography, '{}'), \
         ($1 || '-sight-3', $1, 'Sight Three', 'sightseeing', 'saving', 20000, 60, ST_SetSRID(ST_MakePoint(108.018, 12.018), 4326)::geography, '{}'), \
         ($1 || '-eat-3', $1, 'Eat Three', 'eating', 'saving', 50000, 45, ST_SetSRID(ST_MakePoint(108.028, 12.028), 4326)::geography, '{}'), \
         ($1 || '-cafe', $1, 'Cafe One', 'cafe', 'saving', 35000, 45, ST_SetSRID(ST_MakePoint(108.03, 12.03), 4326)::geography, '{}'), \
         ($1 || '-lodge', $1, 'Lodge One', 'lodging', 'saving', 300000, 480, ST_SetSRID(ST_MakePoint(108.04, 12.04), 4326)::geography, '{}')",
    )
    .bind(dest)
    .execute(&pool)
    .await
    .expect("insert places");
    pool
}

async fn post_generate(pool: &sqlx::PgPool, payload: Value) -> (StatusCode, Value) {
    let response = backend::build_router(pool.clone())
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
    (status, serde_json::from_slice(&bytes).expect("parse JSON"))
}

fn lodging_stops(day: &Value) -> usize {
    day["items"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|item| item["place_type"] == "lodging")
        .count()
}

#[tokio::test]
async fn trip_cost_counts_nights_rooms_and_scales_with_travelers() {
    let dest = "test-trip-cost";
    let pool = setup_pool_with_destination(dest).await;

    // 1-day trip: no night stayed, so no lodging stop and zero lodging cost.
    let (status, one_day) = post_generate(
        &pool,
        json!({"destination_id": dest, "days": 1, "budget_mode": "saving", "travelers": 1}),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{one_day}");
    assert_eq!(one_day["cost_breakdown"]["lodging"], 0);
    assert_eq!(lodging_stops(&one_day["days"][0]), 0);

    // 3-day trip, 3 travelers: 2 nights x 2 rooms x 300_000; last day has no lodging stop.
    let (status, three_days) = post_generate(
        &pool,
        json!({"destination_id": dest, "days": 3, "budget_mode": "saving", "travelers": 3}),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{three_days}");
    assert_eq!(three_days["travelers"], 3);
    assert_eq!(three_days["cost_breakdown"]["lodging"], 1_200_000);
    let days = three_days["days"].as_array().unwrap();
    assert_eq!(lodging_stops(&days[0]), 1);
    assert_eq!(lodging_stops(&days[1]), 1);
    assert_eq!(lodging_stops(&days[2]), 0);
    assert!(
        three_days["cost_label"]
            .as_str()
            .is_some_and(|label| label.contains("cho 3 người") && label.contains("ước tính")),
        "label must name the group and keep the estimate disclaimer: {:?}",
        three_days["cost_label"]
    );

    // Same 2-day plan for 1 vs 4 travelers: food/tickets x4, lodging x2 rooms, movement unchanged.
    let mut by_travelers = Vec::new();
    for travelers in [1, 4] {
        let (status, body) = post_generate(
            &pool,
            json!({"destination_id": dest, "days": 2, "budget_mode": "saving", "travelers": travelers}),
        )
        .await;
        assert_eq!(status, StatusCode::OK, "{body}");
        by_travelers.push(body["cost_breakdown"].clone());
    }
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(dest)
        .execute(&pool)
        .await
        .expect("cleanup");

    let (solo, group) = (&by_travelers[0], &by_travelers[1]);
    let solo_food = solo["food"].as_i64().unwrap();
    let solo_tickets = solo["tickets"].as_i64().unwrap();
    assert!(solo_food > 0 && solo_tickets > 0, "{solo}");
    assert_eq!(group["food"].as_i64(), Some(4 * solo_food));
    assert_eq!(group["tickets"].as_i64(), Some(4 * solo_tickets));
    assert_eq!(solo["lodging"], 300_000);
    assert_eq!(group["lodging"], 2 * 300_000);
    assert_eq!(solo["movement"], group["movement"]);
}

#[tokio::test]
async fn travelers_defaults_to_two_and_rejects_out_of_bound_values() {
    let dest = "test-trip-travelers";
    let pool = setup_pool_with_destination(dest).await;

    let (status, body) = post_generate(
        &pool,
        json!({"destination_id": dest, "days": 2, "budget_mode": "saving"}),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{body}");
    assert_eq!(body["travelers"], 2);
    assert_eq!(body["cost_breakdown"]["lodging"], 300_000);

    for travelers in [0, 21] {
        let (status, body) = post_generate(
            &pool,
            json!({"destination_id": dest, "days": 2, "budget_mode": "saving", "travelers": travelers}),
        )
        .await;
        assert_eq!(status, StatusCode::BAD_REQUEST, "{body}");
        assert!(
            body.to_string()
                .contains("travelers must be between 1 and 20"),
            "{body}"
        );
    }
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(dest)
        .execute(&pool)
        .await
        .expect("cleanup");
}
