use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use axum::body::Body;
use axum::http::{Request, StatusCode};
use backend::cache::ItineraryTemplateCache;
use backend::llm::{LlmClientError, LlmFuture, LlmPlannerClient, LlmPlanningPrompt};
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

async fn get_json(app: axum::Router, uri: &str) -> (StatusCode, Value) {
    let response = app
        .oneshot(
            Request::builder()
                .method("GET")
                .uri(uri)
                .body(Body::empty())
                .expect("build GET request"),
        )
        .await
        .expect("execute GET request");

    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("read response body")
        .to_bytes();
    let body: Value = if bytes.is_empty() {
        Value::Null
    } else {
        serde_json::from_slice(&bytes).unwrap_or(Value::Null)
    };
    (status, body)
}

#[tokio::test]
async fn slice_1_get_destinations_returns_paginated_vietnam_wide_coverage() {
    let pool = setup_test_pool().await;

    let (status_p0, page_0) = get_json(
        backend::build_router(pool.clone()),
        "/api/destinations?offset=0&limit=4",
    )
    .await;

    assert_eq!(status_p0, StatusCode::OK);
    assert_eq!(page_0["offset"], 0);
    assert_eq!(page_0["limit"], 4);
    let total_count = page_0["total_count"].as_i64().expect("total_count");
    assert!(
        total_count >= 9,
        "expected >= 9 Vietnam-wide Destinations, got {total_count}"
    );
    assert_eq!(page_0["has_more"], true);

    let items_0 = page_0["items"].as_array().expect("items array");
    assert_eq!(items_0.len(), 4);

    let (status_all, all_page) = get_json(
        backend::build_router(pool),
        "/api/destinations?offset=0&limit=50",
    )
    .await;
    assert_eq!(status_all, StatusCode::OK);
    assert_eq!(all_page["has_more"], false);

    let all_items = all_page["items"].as_array().expect("all items");
    let ids: Vec<&str> = all_items
        .iter()
        .map(|item| item["destination_id"].as_str().expect("destination_id"))
        .collect();

    // Ordered deterministically by destination_id ASC.
    let mut sorted_ids = ids.clone();
    sorted_ids.sort();
    assert_eq!(ids, sorted_ids);

    for required in [
        "da-lat",
        "da-nang",
        "ha-noi",
        "ho-chi-minh",
        "hoi-an",
        "hue",
        "nha-trang",
        "phu-quoc",
        "sa-pa",
    ] {
        let entry = all_items
            .iter()
            .find(|item| item["destination_id"] == required)
            .unwrap_or_else(|| panic!("missing Destination '{required}'"));
        assert!(!entry["name"].as_str().unwrap_or("").is_empty());
        assert!(!entry["province"].as_str().unwrap_or("").is_empty());
        assert!(
            entry["place_count"].as_i64().unwrap_or(0) >= 6,
            "expected >= 6 Places for {required}"
        );
        assert_eq!(
            entry["verified_review_count"].as_i64(),
            Some(0),
            "seeded data for {required} must stay honestly unverified"
        );
        assert!(
            entry["unverified_review_count"].as_i64().unwrap_or(0) >= 1,
            "expected unverified seed Reviews for {required}"
        );
        // Compact payload check: geometry/coords are omitted from summary list.
        assert!(entry.get("center").is_none());
        assert!(entry.get("places").is_none());
    }
}

async fn post_generate(app: axum::Router, payload: Value) -> (StatusCode, Value) {
    let response = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/api/itineraries/generate")
                .header("content-type", "application/json")
                .body(Body::from(payload.to_string()))
                .expect("build POST request"),
        )
        .await
        .expect("execute POST request");

    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("read body")
        .to_bytes();
    let body: Value = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
    (status, body)
}

#[tokio::test]
async fn slice_2_get_destination_places_supports_paging_filtering_and_honest_verification() {
    let pool = setup_test_pool().await;

    let (status_p0, page_0) = get_json(
        backend::build_router(pool.clone()),
        "/api/destinations/ha-noi/places?offset=0&limit=3",
    )
    .await;

    assert_eq!(status_p0, StatusCode::OK);
    assert_eq!(page_0["destination_id"], "ha-noi");
    assert_eq!(page_0["offset"], 0);
    assert_eq!(page_0["limit"], 3);
    assert!(page_0["total_count"].as_i64().unwrap_or(0) >= 10);
    assert_eq!(page_0["has_more"], true);
    assert_eq!(page_0["items"].as_array().unwrap().len(), 3);
    assert!(
        page_0["source_quality_note"]
            .as_str()
            .is_some_and(|s| !s.is_empty()),
        "expected honest source_quality_note for ha-noi"
    );
    assert_vietnamese_note(page_0["source_quality_note"].as_str().unwrap());

    let (status_filtered, filtered) = get_json(
        backend::build_router(pool.clone()),
        "/api/destinations/da-nang/places?place_type=eating&budget_tier=comfort",
    )
    .await;

    assert_eq!(status_filtered, StatusCode::OK);
    assert_eq!(filtered["has_more"], false);
    let filtered_items = filtered["items"].as_array().unwrap();
    assert!(!filtered_items.is_empty());
    for item in filtered_items {
        assert_eq!(item["place_type"], "eating");
        assert_eq!(item["budget_tier"], "comfort");
        assert_eq!(item["verification_status"], "unverified");
        assert_eq!(item["verified_review_count"], 0);
    }

    let (status_pq, pq_page) = get_json(
        backend::build_router(pool.clone()),
        "/api/destinations/phu-quoc/places?offset=0&limit=20",
    )
    .await;
    assert_eq!(status_pq, StatusCode::OK);
    let bai_sao = pq_page["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|item| item["place_id"] == "pq-bai-sao")
        .expect("pq-bai-sao in phu-quoc places");
    assert_eq!(bai_sao["verified_review_count"], 0);
    assert_eq!(bai_sao["unverified_review_count"], 0);
    assert_eq!(bai_sao["verification_status"], "unverified");
    assert!(bai_sao.get("review_summary").is_none());

    let (status_404, _) = get_json(
        backend::build_router(pool.clone()),
        "/api/destinations/does-not-exist/places",
    )
    .await;
    assert_eq!(status_404, StatusCode::NOT_FOUND);

    let (status_400, _) = get_json(
        backend::build_router(pool),
        "/api/destinations/ha-noi/places?place_type=invalid_type",
    )
    .await;
    assert_eq!(status_400, StatusCode::BAD_REQUEST);
}

#[tokio::test]
async fn slice_3_post_generate_works_across_north_central_south_with_material_budget_mode_diff_and_quality_note()
 {
    let pool = setup_test_pool().await;

    for (dest_id, expected_name) in [
        ("ha-noi", "Hà Nội"),
        ("da-nang", "Đà Nẵng"),
        ("ho-chi-minh", "TP. Hồ Chí Minh"),
        ("da-lat", "Đà Lạt"),
    ] {
        let (saving_status, saving_body) = post_generate(
            backend::build_router(pool.clone()),
            json!({
                "destination_id": dest_id,
                "days": 2,
                "budget_mode": "saving",
                "preferences": ["good_food", "nice_views"]
            }),
        )
        .await;
        assert_eq!(saving_status, StatusCode::OK, "saving failed for {dest_id}");
        assert_eq!(saving_body["destination_name"], expected_name);
        assert!(
            saving_body["source_quality_note"]
                .as_str()
                .is_some_and(|s| !s.is_empty()),
            "expected source_quality_note for unverified seed destination {dest_id}"
        );
        assert_vietnamese_note(saving_body["source_quality_note"].as_str().unwrap());

        let (comfort_status, comfort_body) = post_generate(
            backend::build_router(pool.clone()),
            json!({
                "destination_id": dest_id,
                "days": 2,
                "budget_mode": "comfort",
                "preferences": ["good_food", "nice_views"]
            }),
        )
        .await;
        assert_eq!(
            comfort_status,
            StatusCode::OK,
            "comfort failed for {dest_id}"
        );

        let mut saving_ids = Vec::new();
        for day in saving_body["days"].as_array().unwrap() {
            for item in day["items"].as_array().unwrap() {
                let pid = item["place_id"].as_str().unwrap().to_string();
                let exists: bool = sqlx::query_scalar(
                    "SELECT EXISTS(SELECT 1 FROM places WHERE place_id = $1 AND destination_id = $2)",
                )
                .bind(&pid)
                .bind(dest_id)
                .fetch_one(&pool)
                .await
                .unwrap();
                assert!(exists, "{pid} must exist in DB for {dest_id}");
                saving_ids.push(pid);
            }
        }

        let mut comfort_ids = Vec::new();
        for day in comfort_body["days"].as_array().unwrap() {
            for item in day["items"].as_array().unwrap() {
                let pid = item["place_id"].as_str().unwrap().to_string();
                let exists: bool = sqlx::query_scalar(
                    "SELECT EXISTS(SELECT 1 FROM places WHERE place_id = $1 AND destination_id = $2)",
                )
                .bind(&pid)
                .bind(dest_id)
                .fetch_one(&pool)
                .await
                .unwrap();
                assert!(exists, "{pid} must exist in DB for {dest_id}");
                comfort_ids.push(pid);
            }
        }

        assert_ne!(
            saving_ids, comfort_ids,
            "saving vs comfort must pick distinct Places in {dest_id}"
        );
        let saving_total = saving_body["total_est_cost"].as_i64().unwrap();
        let comfort_total = comfort_body["total_est_cost"].as_i64().unwrap();
        // 1.5x, not 2x: with no repeated Place, small seed sets push day 2 of a saving trip
        // onto pricier fresh Places.
        assert!(
            comfort_total * 2 > saving_total * 3,
            "expected comfort_total ({comfort_total}) > 1.5 * saving_total ({saving_total}) in {dest_id}"
        );
    }

    // Verified destination must omit source_quality_note (no fake warning).
    let verified_dest = "test-verified-quality-note";
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(verified_dest)
        .execute(&pool)
        .await
        .unwrap();
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Verified City', 'Test', ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography)",
    )
    .bind(verified_dest)
    .execute(&pool)
    .await
    .unwrap();
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) \
         VALUES ('tvq-eat', $1, 'Quán Chuẩn', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.01, 12.01), 4326)::geography, '{}')",
    )
    .bind(verified_dest)
    .execute(&pool)
    .await
    .unwrap();
    sqlx::query(
        "INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified) \
         VALUES ('rev-tvq-1', 'tvq-eat', 'https://www.youtube.com/watch?v=verified1', 'Verified Channel', TRUE)",
    )
    .execute(&pool)
    .await
    .unwrap();
    sqlx::query(
        "INSERT INTO review_chunks (chunk_id, review_id, place_id, chunk_index, cleaned_text, content_hash, is_verified) \
         VALUES ('chk-tvq-1', 'rev-tvq-1', 'tvq-eat', 0, 'Món ăn sạch sẽ, rõ giá.', 'tvq-h1', TRUE)",
    )
    .execute(&pool)
    .await
    .unwrap();

    let (v_status, v_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": verified_dest,
            "days": 1,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(verified_dest)
        .execute(&pool)
        .await
        .unwrap();

    assert_eq!(v_status, StatusCode::OK);
    assert!(
        v_body.get("source_quality_note").is_none(),
        "fully verified Itinerary must omit source_quality_note, got {:?}",
        v_body.get("source_quality_note")
    );
}

struct CountingFallbackLlm {
    calls: AtomicUsize,
}

impl CountingFallbackLlm {
    fn new() -> Self {
        Self {
            calls: AtomicUsize::new(0),
        }
    }

    fn call_count(&self) -> usize {
        self.calls.load(Ordering::SeqCst)
    }
}

impl LlmPlannerClient for CountingFallbackLlm {
    fn provider_name(&self) -> &str {
        "counting-fallback"
    }

    fn plan_itinerary<'a>(&'a self, _prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a> {
        self.calls.fetch_add(1, Ordering::SeqCst);
        Box::pin(async { Err(LlmClientError::NotConfigured) })
    }
}

async fn post_generate_with_headers(
    app: axum::Router,
    payload: Value,
    auth_header: Option<&str>,
) -> (StatusCode, Value) {
    let mut builder = Request::builder()
        .method("POST")
        .uri("/api/itineraries/generate")
        .header("content-type", "application/json");
    if let Some(auth) = auth_header {
        builder = builder.header("authorization", auth);
    }
    let response = app
        .oneshot(
            builder
                .body(Body::from(payload.to_string()))
                .expect("build POST request"),
        )
        .await
        .expect("execute POST request");

    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("read body")
        .to_bytes();
    let body: Value = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
    (status, body)
}

#[tokio::test]
async fn slice_4_normalized_template_cache_reuses_non_pii_requests_without_leaking_modes_or_pii() {
    let pool = setup_test_pool().await;
    let llm = Arc::new(CountingFallbackLlm::new());
    let app = backend::build_router_with_llm_and_cache(
        pool.clone(),
        llm.clone(),
        Arc::new(ItineraryTemplateCache::default()),
    );

    // 1) Initial request includes unsorted/duplicate preferences + PII tokens & auth header.
    let (s1, b1) = post_generate_with_headers(
        app.clone(),
        json!({
            "destination_id": "ha-noi",
            "days": 1,
            "budget_mode": "saving",
            "preferences": [
                "nice_views",
                " good_food ",
                "good_food",
                "email:alice@example.com",
                "user_id=usr-99"
            ]
        }),
        Some("Bearer secret-jwt-token-123"),
    )
    .await;
    assert_eq!(s1, StatusCode::OK);
    assert_eq!(llm.call_count(), 1);
    assert_eq!(b1["preferences"], json!(["good_food", "nice_views"]));

    // 2) Normalized equivalent request hits cache without calling LLM again and has zero PII.
    let (s2, b2) = post_generate_with_headers(
        app.clone(),
        json!({
            "destination_id": "ha-noi",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food", "nice_views"]
        }),
        None,
    )
    .await;
    assert_eq!(s2, StatusCode::OK);
    assert_eq!(
        llm.call_count(),
        1,
        "expected cache hit for normalized request"
    );
    assert_eq!(b2, b1);
    let b2_text = b2.to_string();
    assert!(!b2_text.contains("alice@example.com"));
    assert!(!b2_text.contains("usr-99"));
    assert!(!b2_text.contains("secret-jwt-token-123"));

    // 3) Distinct BudgetMode misses cache and produces distinct comfort Itinerary.
    let (s3, b3) = post_generate_with_headers(
        app.clone(),
        json!({
            "destination_id": "ha-noi",
            "days": 1,
            "budget_mode": "comfort",
            "preferences": ["good_food", "nice_views"]
        }),
        None,
    )
    .await;
    assert_eq!(s3, StatusCode::OK);
    assert_eq!(llm.call_count(), 2);
    assert_eq!(b3["budget_mode"], "comfort");
    assert_ne!(b3["total_est_cost"], b1["total_est_cost"]);

    // 4) Distinct preferences miss cache.
    let (s4, _) = post_generate_with_headers(
        app.clone(),
        json!({
            "destination_id": "ha-noi",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["rest"]
        }),
        None,
    )
    .await;
    assert_eq!(s4, StatusCode::OK);
    assert_eq!(llm.call_count(), 3);

    // 5) Distinct spatial/filter parameters miss cache.
    let (s5, _) = post_generate_with_headers(
        app.clone(),
        json!({
            "destination_id": "ha-noi",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food", "nice_views"],
            "radius_km": 3.0,
            "place_types": ["eating", "sightseeing"]
        }),
        None,
    )
    .await;
    assert_eq!(s5, StatusCode::OK);
    assert_eq!(llm.call_count(), 4);

    // 5b) Cache key keeps destination_id case-sensitive ("HA-NOI" must 404 instead of hitting "ha-noi").
    let (s_upper, _) = post_generate_with_headers(
        app,
        json!({
            "destination_id": "HA-NOI",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food", "nice_views"]
        }),
        None,
    )
    .await;
    assert_eq!(s_upper, StatusCode::NOT_FOUND);

    // 6) Short-TTL expiration forces fresh recomputation.
    let short_llm = Arc::new(CountingFallbackLlm::new());
    let short_cache = Arc::new(ItineraryTemplateCache::new(Duration::from_millis(30), 64));
    let short_app =
        backend::build_router_with_llm_and_cache(pool.clone(), short_llm.clone(), short_cache);

    let req_payload = json!({
        "destination_id": "da-nang",
        "days": 1,
        "budget_mode": "saving",
        "preferences": ["good_food"]
    });
    let (t1, _) = post_generate(short_app.clone(), req_payload.clone()).await;
    assert_eq!(t1, StatusCode::OK);
    assert_eq!(short_llm.call_count(), 1);

    tokio::time::sleep(Duration::from_millis(50)).await;

    let (t2, _) = post_generate(short_app, req_payload).await;
    assert_eq!(t2, StatusCode::OK);
    assert_eq!(
        short_llm.call_count(),
        2,
        "expired short-TTL entry must recompute"
    );

    // 7) Transient LLM errors must NOT be cached even when an explicit cache is attached.
    struct TransientErrorLlm {
        calls: AtomicUsize,
    }
    impl LlmPlannerClient for TransientErrorLlm {
        fn provider_name(&self) -> &str {
            "transient-error"
        }
        fn plan_itinerary<'a>(&'a self, _prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a> {
            self.calls.fetch_add(1, Ordering::SeqCst);
            Box::pin(async { Err(LlmClientError::Timeout) })
        }
    }
    let err_llm = Arc::new(TransientErrorLlm {
        calls: AtomicUsize::new(0),
    });
    let err_cache_app = backend::build_router_with_llm_and_cache(
        pool.clone(),
        err_llm.clone(),
        Arc::new(ItineraryTemplateCache::default()),
    );
    let err_req = json!({
        "destination_id": "da-lat",
        "days": 1,
        "budget_mode": "saving",
        "preferences": ["good_food"]
    });
    let (e1, _) = post_generate(err_cache_app.clone(), err_req.clone()).await;
    let (e2, _) = post_generate(err_cache_app, err_req.clone()).await;
    assert_eq!(e1, StatusCode::OK);
    assert_eq!(e2, StatusCode::OK);
    assert_eq!(
        err_llm.calls.load(Ordering::SeqCst),
        2,
        "transient LLM fallback responses must not be cached"
    );

    // 8) Default build_router_with_llm keeps cache opt-in (disabled unless env var is true).
    if std::env::var("ENABLE_ITINERARY_TEMPLATE_CACHE").is_err() {
        let uncached_llm = Arc::new(CountingFallbackLlm::new());
        let uncached_app = backend::build_router_with_llm(pool, uncached_llm.clone());
        let (u1, _) = post_generate(uncached_app.clone(), err_req.clone()).await;
        let (u2, _) = post_generate(uncached_app, err_req).await;
        assert_eq!(u1, StatusCode::OK);
        assert_eq!(u2, StatusCode::OK);
        assert_eq!(uncached_llm.call_count(), 2);
    }
}
