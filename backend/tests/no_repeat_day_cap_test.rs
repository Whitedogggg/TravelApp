use std::collections::HashSet;
use std::sync::Arc;

use axum::body::Body;
use axum::http::{Request, StatusCode};
use backend::domain::{
    BudgetMode, BudgetTier, GenerateItineraryRequest, PlaceRecord, PlaceType,
    build_grounded_itinerary,
};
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
        message.contains(&format!("tối đa {max_days} ngày")),
        "{message}"
    );
}

/// Every Place of a Destination through the public places API, as planner input.
async fn destination_places(pool: &sqlx::PgPool, destination_id: &str) -> Vec<PlaceRecord> {
    let mut places = Vec::new();
    loop {
        let app = backend::build_router_with_llm(pool.clone(), Arc::new(NoopFallbackLlmClient));
        let uri = format!(
            "/api/destinations/{destination_id}/places?limit=50&offset={}",
            places.len()
        );
        let (status, body) = call(app, "GET", &uri, None).await;
        assert_eq!(status, StatusCode::OK, "{body}");
        for item in body["items"].as_array().expect("items") {
            places.push(PlaceRecord {
                place_id: item["place_id"].as_str().unwrap().to_string(),
                name: item["name"].as_str().unwrap().to_string(),
                place_type: PlaceType::parse(item["place_type"].as_str().unwrap()).unwrap(),
                budget_tier: BudgetTier::parse(item["budget_tier"].as_str().unwrap()).unwrap(),
                est_cost: item["est_cost"].as_i64(),
                price_min: item["price_min"].as_i64(),
                price_max: item["price_max"].as_i64(),
                avg_duration_mins: item["avg_duration_mins"].as_i64().unwrap() as i32,
                duration_is_estimate: false,
                lat: item["lat"].as_f64().unwrap(),
                lng: item["lng"].as_f64().unwrap(),
                cluster_id: None,
                tags: Vec::new(),
                is_sample: item["is_sample"].as_bool().unwrap(),
                review_chunks: Vec::new(),
            });
        }
        if !body["has_more"].as_bool().unwrap() {
            break;
        }
    }
    // Sample Places drop out of planning once real ones exist.
    if places.iter().any(|p| !p.is_sample) {
        places.retain(|p| !p.is_sample);
    }
    places
}

/// Largest day count the deterministic planner actually fills (a meal and an activity per day).
fn planner_capacity(destination_id: &str, budget_mode: BudgetMode, places: &[PlaceRecord]) -> u64 {
    let allowed: Vec<PlaceRecord> = places
        .iter()
        .filter(|p| {
            p.place_type != PlaceType::Lodging || budget_mode.allows_lodging_tier(p.budget_tier)
        })
        .cloned()
        .collect();
    let filled = |days: u8| {
        let request = GenerateItineraryRequest {
            destination_id: destination_id.to_string(),
            days,
            travelers: 2,
            budget_mode,
            preferences: Vec::new(),
            radius_km: None,
            center_lat: None,
            center_lng: None,
            place_types: Vec::new(),
            budget_tiers: Vec::new(),
        };
        build_grounded_itinerary(&request, String::new(), &allowed).is_some_and(|itinerary| {
            itinerary.days.len() == usize::from(days)
                && itinerary.days.iter().all(|day| {
                    let has = |types: &[PlaceType]| {
                        day.items.iter().any(|i| types.contains(&i.place_type))
                    };
                    has(&[PlaceType::Eating]) && has(&[PlaceType::Sightseeing, PlaceType::Cafe])
                })
        })
    };
    let capacity = (1..=14u8)
        .take_while(|&days| filled(days))
        .last()
        .unwrap_or(0);
    let lodging_lost = places.iter().any(|p| p.place_type == PlaceType::Lodging)
        && !allowed.iter().any(|p| p.place_type == PlaceType::Lodging);
    u64::from(if lodging_lost {
        capacity.min(1)
    } else {
        capacity
    })
}

#[tokio::test]
async fn max_days_matches_the_planner_capacity_on_seed_data() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    for (destination_id, max_days) in seeded_max_days(&pool).await {
        if destination_id.starts_with("test-") {
            continue;
        }
        let places = destination_places(&pool, &destination_id).await;
        let capacity = planner_capacity(&destination_id, BudgetMode::Saving, &places).min(
            planner_capacity(&destination_id, BudgetMode::Comfort, &places),
        );
        assert_eq!(max_days, capacity, "{destination_id}");
    }
}
