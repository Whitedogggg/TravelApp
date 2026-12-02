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

async fn send(
    app: axum::Router,
    method: &str,
    uri: &str,
    body: Option<Value>,
) -> (StatusCode, Value) {
    let request = Request::builder()
        .method(method)
        .uri(uri)
        .header("content-type", "application/json");
    let request = match body {
        Some(body) => request.body(Body::from(body.to_string())),
        None => request.body(Body::empty()),
    }
    .expect("build request");
    let response = app.oneshot(request).await.expect("execute request");
    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("read body")
        .to_bytes();
    (
        status,
        serde_json::from_slice(&bytes).expect("parse JSON response"),
    )
}

fn assert_synthetic_review(item: &Value) {
    assert_eq!(
        item["is_sample"], true,
        "seed review must be sample: {item}"
    );
    let url = item["source_url"].as_str().expect("source_url");
    assert!(
        url.starts_with("https://example.com/"),
        "fake domain expected, got {url}"
    );
    let attribution = item["attribution"].as_str().expect("attribution");
    assert!(
        attribution.contains("@du_lieu_mau"),
        "fake handle expected, got {attribution}"
    );
}

#[tokio::test]
async fn seed_reviews_are_synthetic_and_flagged_as_sample_on_both_feeds() {
    let pool = setup_test_pool().await;

    let (status, page) = send(
        backend::build_router(pool.clone()),
        "GET",
        "/api/places/dl-banh-mi-xiu-mai-bh/reviews?limit=20",
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    let items = page["items"].as_array().expect("items");
    assert!(!items.is_empty());
    items.iter().for_each(assert_synthetic_review);

    for destination in ["da-lat", "ha-noi"] {
        let (status, feed) = send(
            backend::build_router(pool.clone()),
            "GET",
            &format!("/api/destinations/{destination}/reviews?limit=50"),
            None,
        )
        .await;
        assert_eq!(status, StatusCode::OK);
        let items = feed["items"].as_array().expect("items");
        assert!(!items.is_empty());
        items.iter().for_each(assert_synthetic_review);
    }
}

#[tokio::test]
async fn seed_places_are_flagged_as_sample_and_lodging_names_look_synthetic() {
    let pool = setup_test_pool().await;

    let (status, page) = send(
        backend::build_router(pool.clone()),
        "GET",
        "/api/destinations/da-lat/places?limit=50",
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    let items = page["items"].as_array().expect("items");
    assert!(!items.is_empty());
    for place in items {
        assert_eq!(
            place["is_sample"], true,
            "seed place must be sample: {place}"
        );
        if place["place_type"] == "lodging" {
            let name = place["name"].as_str().expect("name");
            assert!(
                name.contains("mẫu"),
                "lodging name must look synthetic, got {name}"
            );
        }
    }

    let (status, itinerary) = send(
        backend::build_router(pool),
        "POST",
        "/api/itineraries/generate",
        Some(json!({
            "destination_id": "da-lat",
            "days": 2,
            "travelers": 2,
            "budget_mode": "saving",
            "preferences": []
        })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{itinerary}");
    for day in itinerary["days"].as_array().expect("days") {
        for item in day["items"].as_array().expect("items") {
            assert_eq!(
                item["is_sample"], true,
                "seed itinerary stop must be sample: {item}"
            );
        }
    }
}
