use std::sync::Arc;

use axum::body::Body;
use axum::http::{Request, StatusCode};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

/// Each test uses its own Destination so parallel tests never share rows.
/// Six sightseeing Places with the given duration, plus eating, cafe and lodging nearby.
async fn setup_destination(pool: &sqlx::PgPool, dest: &str, sight_mins: i32) {
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(dest)
        .execute(pool)
        .await
        .expect("cleanup");
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Start Time Town', 'Test Province', ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography)",
    )
    .bind(dest)
    .execute(pool)
    .await
    .expect("insert destination");
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) \
         SELECT $1 || '-sight-' || i, $1, 'Sight ' || i, 'sightseeing', 'saving', 20000, $2, \
                ST_SetSRID(ST_MakePoint(108.0 + i * 0.002, 12.0), 4326)::geography, '{}' \
         FROM generate_series(1, 6) AS i",
    )
    .bind(dest)
    .bind(sight_mins)
    .execute(pool)
    .await
    .expect("insert sightseeing");
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ($1 || '-eat-1', $1, 'Eat One', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.004, 12.002), 4326)::geography, '{}'), \
         ($1 || '-eat-2', $1, 'Eat Two', 'eating', 'saving', 45000, 45, ST_SetSRID(ST_MakePoint(108.006, 12.002), 4326)::geography, '{}'), \
         ($1 || '-cafe', $1, 'Cafe One', 'cafe', 'saving', 35000, 45, ST_SetSRID(ST_MakePoint(108.008, 12.002), 4326)::geography, '{}'), \
         ($1 || '-lodge', $1, 'Lodge One', 'lodging', 'saving', 300000, 480, ST_SetSRID(ST_MakePoint(108.01, 12.004), 4326)::geography, '{}')",
    )
    .bind(dest)
    .execute(pool)
    .await
    .expect("insert places");
}

async fn generate(pool: &sqlx::PgPool, dest: &str, days: u8) -> Value {
    let llm = Arc::new(backend::llm::NoopFallbackLlmClient);
    let response = backend::build_router_with_llm(pool.clone(), llm)
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/api/itineraries/generate")
                .header("content-type", "application/json")
                .body(Body::from(
                    json!({"destination_id": dest, "days": days, "budget_mode": "saving"})
                        .to_string(),
                ))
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
    assert_eq!(status, StatusCode::OK, "{body}");
    body
}

/// "HH:MM" -> minutes since midnight.
fn minutes(item: &Value) -> i64 {
    let raw = item["start_time"].as_str().expect("start_time string");
    let (h, m) = raw.split_once(':').expect("HH:MM");
    assert_eq!(raw.len(), 5, "start_time must be HH:MM: {raw}");
    h.parse::<i64>().unwrap() * 60 + m.parse::<i64>().unwrap()
}

fn sightseeing_per_day(body: &Value) -> usize {
    body["days"][0]["items"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|item| item["place_type"] == "sightseeing")
        .count()
}

#[tokio::test]
async fn every_stop_has_a_start_time_that_follows_durations_meal_windows_and_night_lodging() {
    let pool = backend::connect_and_migrate(5).await.expect("connect");
    let dest = "test-start-times";
    setup_destination(&pool, dest, 60).await;
    let body = generate(&pool, dest, 2).await;
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(dest)
        .execute(&pool)
        .await
        .expect("cleanup");

    for day in body["days"].as_array().unwrap() {
        let items = day["items"].as_array().unwrap();
        assert!(
            (8 * 60..9 * 60).contains(&minutes(&items[0])),
            "day starts around 08:00: {day}"
        );
        for pair in items.windows(2) {
            let (prev, next) = (&pair[0], &pair[1]);
            assert!(
                minutes(next) >= minutes(prev) + prev["avg_duration_mins"].as_i64().unwrap(),
                "next stop starts after previous stop ends: {prev} -> {next}"
            );
        }
        for item in items {
            let start = minutes(item);
            match item["time_slot"].as_str().unwrap() {
                "lunch" => assert!((11 * 60..=13 * 60).contains(&start), "lunch {item}"),
                "evening" if item["place_type"] == "eating" => {
                    assert!((17 * 60 + 30..=20 * 60).contains(&start), "dinner {item}")
                }
                _ => {}
            }
        }
        if let Some(lodging) = items.iter().position(|i| i["place_type"] == "lodging") {
            assert_eq!(lodging, items.len() - 1, "lodging is the last stop: {day}");
            assert!(
                minutes(&items[lodging]) >= 20 * 60,
                "lodging at night: {day}"
            );
        }
    }
    assert!(
        body["days"][0]["items"]
            .as_array()
            .unwrap()
            .iter()
            .any(|i| i["place_type"] == "lodging"),
        "first day of a 2-day trip ends at lodging"
    );
}

#[tokio::test]
async fn short_sightseeing_durations_fit_more_stops_into_a_day() {
    let pool = backend::connect_and_migrate(5).await.expect("connect");
    let (short_dest, long_dest) = ("test-start-times-short", "test-start-times-long");
    setup_destination(&pool, short_dest, 45).await;
    setup_destination(&pool, long_dest, 180).await;
    let short = generate(&pool, short_dest, 1).await;
    let long = generate(&pool, long_dest, 1).await;
    sqlx::query("DELETE FROM destinations WHERE destination_id = ANY($1)")
        .bind(vec![short_dest, long_dest])
        .execute(&pool)
        .await
        .expect("cleanup");

    let (short_count, long_count) = (sightseeing_per_day(&short), sightseeing_per_day(&long));
    assert!(long_count >= 1, "{long}");
    assert!(
        short_count > long_count,
        "short visits ({short_count}) should outnumber long visits ({long_count})"
    );
}
