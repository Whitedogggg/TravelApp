use std::sync::{Arc, Mutex};

use axum::body::Body;
use axum::http::{Request, StatusCode};
use backend::llm::{
    LlmClientError, LlmFuture, LlmPlannerClient, LlmPlanningPrompt, NoopFallbackLlmClient,
};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

const SEEDED_DESTINATIONS: [&str; 9] = [
    "da-lat",
    "ha-noi",
    "sa-pa",
    "hue",
    "da-nang",
    "hoi-an",
    "nha-trang",
    "ho-chi-minh",
    "phu-quoc",
];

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
        .expect("body")
        .to_bytes();
    (status, serde_json::from_slice(&bytes).expect("parse JSON"))
}

fn lodging_items(body: &Value) -> Vec<(String, String)> {
    body["days"]
        .as_array()
        .expect("days")
        .iter()
        .flat_map(|day| day["items"].as_array().expect("items").iter())
        .filter(|item| item["place_type"] == "lodging")
        .map(|item| {
            (
                item["place_id"].as_str().unwrap().to_string(),
                item["budget_tier"].as_str().unwrap().to_string(),
            )
        })
        .collect()
}

struct ScriptedLlm(Mutex<Vec<String>>);

impl LlmPlannerClient for ScriptedLlm {
    fn provider_name(&self) -> &str {
        "scripted-wrong-tier"
    }

    fn plan_itinerary<'a>(&'a self, _prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a> {
        let next = self.0.lock().unwrap().pop().ok_or_else(|| {
            LlmClientError::InvalidResponse("no more scripted responses".to_string())
        });
        Box::pin(async move { next })
    }
}

#[tokio::test]
async fn no_llm_key_planner_never_picks_wrong_tier_lodging_for_any_seeded_destination() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    for destination_id in SEEDED_DESTINATIONS {
        for (mode, forbidden) in [("saving", "comfort"), ("comfort", "saving")] {
            let app = backend::build_router_with_llm(pool.clone(), Arc::new(NoopFallbackLlmClient));
            let (status, body) = post_generate(
                app,
                json!({ "destination_id": destination_id, "days": 2, "travelers": 2, "budget_mode": mode }),
            )
            .await;
            assert_eq!(status, StatusCode::OK, "{destination_id}/{mode}: {body}");
            let lodging = lodging_items(&body);
            assert!(
                !lodging.is_empty(),
                "{destination_id}/{mode} has a night stop"
            );
            for (place_id, tier) in lodging {
                assert_ne!(tier, forbidden, "{destination_id}/{mode} picked {place_id}");
            }
        }
    }
}

#[tokio::test]
async fn llm_proposing_wrong_tier_lodging_falls_back_without_that_lodging() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    // Comfort trip, but the LLM picks the saving-tier hostel for the night (both attempts).
    let wrong_tier = json!({
        "days": [
            { "day_number": 1, "items": [
                { "time_slot": "morning", "place_id": "dl-ho-xuan-huong" },
                { "time_slot": "night", "place_id": "dl-hostel-pho-nui" }
            ]},
            { "day_number": 2, "items": [
                { "time_slot": "morning", "place_id": "dl-an-cafe" }
            ]}
        ]
    })
    .to_string();
    let llm = Arc::new(ScriptedLlm(Mutex::new(vec![
        wrong_tier.clone(),
        wrong_tier,
    ])));
    let app = backend::build_router_with_llm(pool, llm);

    let (status, body) = post_generate(
        app,
        json!({ "destination_id": "da-lat", "days": 2, "travelers": 2, "budget_mode": "comfort" }),
    )
    .await;

    assert_eq!(status, StatusCode::OK, "{body}");
    let lodging = lodging_items(&body);
    assert!(!lodging.is_empty());
    for (place_id, tier) in lodging {
        assert_ne!(place_id, "dl-hostel-pho-nui");
        assert_ne!(tier, "saving");
    }
}

#[tokio::test]
async fn destination_without_allowed_tier_lodging_returns_clear_message() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    let app = backend::build_router_with_llm(pool, Arc::new(NoopFallbackLlmClient));

    // Restricting to saving-tier Places leaves only saving lodging, which comfort may not pick.
    let (status, body) = post_generate(
        app,
        json!({
            "destination_id": "da-lat", "days": 2, "travelers": 2,
            "budget_mode": "comfort", "budget_tiers": ["saving"]
        }),
    )
    .await;

    assert_eq!(status, StatusCode::NOT_FOUND, "{body}");
    let message = body["message"].as_str().expect("message");
    assert!(message.contains("lodging"), "{message}");
    assert!(message.contains("comfort"), "{message}");
}

#[tokio::test]
async fn comfort_still_reaches_saving_tier_dinner_and_favored_extra_stops() {
    let pool = backend::connect_and_migrate(5)
        .await
        .expect("connect + migrate");
    let dest = "test-cr-scoring-only";
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(dest)
        .execute(&pool)
        .await
        .expect("cleanup");
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Scoring Town', 'Test Province', ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography)",
    )
    .bind(dest)
    .execute(&pool)
    .await
    .expect("insert destination");
    // Only saving-tier eating, and a saving-tier sight the Traveler's preference favors.
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ($1 || '-view', $1, 'Comfort View', 'sightseeing', 'comfort', 200000, 60, ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography, '{}'), \
         ($1 || '-favored', $1, 'Favored Sight', 'sightseeing', 'saving', 10000, 60, ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography, '{nice_views,rest}'), \
         ($1 || '-eat-1', $1, 'Eat One', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.001, 12.0), 4326)::geography, '{}'), \
         ($1 || '-eat-2', $1, 'Eat Two', 'eating', 'saving', 45000, 45, ST_SetSRID(ST_MakePoint(108.002, 12.0), 4326)::geography, '{}')",
    )
    .bind(dest)
    .execute(&pool)
    .await
    .expect("insert places");

    let app = backend::build_router_with_llm(pool.clone(), Arc::new(NoopFallbackLlmClient));
    let (status, body) = post_generate(
        app,
        json!({ "destination_id": dest, "days": 1, "budget_mode": "comfort", "preferences": ["nice_views", "rest"] }),
    )
    .await;

    assert_eq!(status, StatusCode::OK, "{body}");
    let items = body["days"][0]["items"].as_array().expect("items");
    let ids: Vec<&str> = items
        .iter()
        .map(|i| i["place_id"].as_str().unwrap())
        .collect();
    assert!(ids.contains(&"test-cr-scoring-only-favored"), "{ids:?}");
    assert!(
        items
            .iter()
            .any(|i| i["time_slot"] == "evening" && i["budget_tier"] == "saving"),
        "comfort trip still gets a (saving-tier) dinner: {ids:?}"
    );
}
