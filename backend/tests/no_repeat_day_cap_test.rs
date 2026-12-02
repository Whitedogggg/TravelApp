use std::collections::HashSet;
use std::sync::Arc;

use axum::body::Body;
use axum::http::{Request, StatusCode};
use backend::llm::NoopFallbackLlmClient;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

async fn call(
    app: axum::Router,
    method: &str,
    uri: &str,
    body: Option<Value>,
) -> (StatusCode, Value) {
    let request = Request::builder()
        .method(method)
        .uri(uri)
        .header("content-type", "application/json")
        .body(body.map_or_else(Body::empty, |b| Body::from(b.to_string())))
        .expect("build request");
    let response = app.oneshot(request).await.expect("execute request");
    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("body")
        .to_bytes();
    (status, serde_json::from_slice(&bytes).expect("parse JSON"))
}

async fn seeded_max_days(pool: &sqlx::PgPool) -> Vec<(String, u64)> {
    let app = backend::build_router_with_llm(pool.clone(), Arc::new(NoopFallbackLlmClient));
    let (status, body) = call(app, "GET", "/api/destinations?limit=50", None).await;
    assert_eq!(status, StatusCode::OK, "{body}");
    body["items"]
        .as_array()
        .expect("items")
        .iter()
        .map(|item| {
            let id = item["destination_id"].as_str().unwrap().to_string();
            let max = item["max_days"]
                .as_u64()
                .unwrap_or_else(|| panic!("{id} exposes max_days: {item}"));
            (id, max)
        })
        .collect()
}

#[tokio::test]
async fn destinations_api_exposes_max_days_per_destination() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    let maxes = seeded_max_days(&pool).await;
    let da_lat = maxes.iter().find(|(id, _)| id == "da-lat").expect("da-lat");
    // Đà Lạt seeds 6 eating Places: one meal per day minimum caps it well under 14.
    assert!((2..14).contains(&da_lat.1), "da-lat max_days {}", da_lat.1);
    for (id, max) in &maxes {
        assert!((1..=14).contains(max), "{id} max_days {max}");
    }
}

#[tokio::test]
async fn no_non_lodging_place_repeats_for_any_seeded_destination_and_allowed_day_count() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    for (destination_id, max_days) in seeded_max_days(&pool).await {
        if destination_id.starts_with("test-") {
            continue;
        }
        for days in 1..=max_days {
            for mode in ["saving", "comfort"] {
                let app =
                    backend::build_router_with_llm(pool.clone(), Arc::new(NoopFallbackLlmClient));
                let (status, body) = call(
                    app,
                    "POST",
                    "/api/itineraries/generate",
                    Some(json!({ "destination_id": destination_id, "days": days, "budget_mode": mode })),
                )
                .await;
                assert_eq!(
                    status,
                    StatusCode::OK,
                    "{destination_id}/{days}/{mode}: {body}"
                );
                let mut seen = HashSet::new();
                for day in body["days"].as_array().expect("days") {
                    let items = day["items"].as_array().expect("items");
                    assert!(
                        items.iter().any(|i| i["place_type"] == "eating")
                            && items
                                .iter()
                                .any(|i| i["place_type"] == "sightseeing"
                                    || i["place_type"] == "cafe"),
                        "{destination_id}/{days}/{mode} day {} has a meal and an activity: {items:?}",
                        day["day_number"]
                    );
                    for item in items.iter().filter(|i| i["place_type"] != "lodging") {
                        let place_id = item["place_id"].as_str().unwrap();
                        assert!(
                            seen.insert(place_id.to_string()),
                            "{destination_id}/{days}/{mode} repeats {place_id}"
                        );
                    }
                }
            }
        }
    }
}

#[tokio::test]
async fn requesting_more_days_than_destination_max_is_rejected_clearly() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    let maxes = seeded_max_days(&pool).await;
    let (destination_id, max_days) = maxes.iter().find(|(id, _)| id == "hoi-an").expect("hoi-an");
    let app = backend::build_router_with_llm(pool.clone(), Arc::new(NoopFallbackLlmClient));
    let (status, body) = call(
        app,
        "POST",
        "/api/itineraries/generate",
        Some(json!({ "destination_id": destination_id, "days": max_days + 1, "budget_mode": "saving" })),
    )
    .await;
    assert_eq!(status, StatusCode::BAD_REQUEST, "{body}");
    let message = body["message"].as_str().expect("message");
    assert!(
        message.contains(&format!("at most {max_days} days")),
        "{message}"
    );
}
