use axum::body::Body;
use axum::http::{Request, StatusCode};
use http_body_util::BodyExt;
use serde_json::Value;
use tower::ServiceExt;

async fn setup_test_pool() -> sqlx::PgPool {
    backend::connect_and_migrate(5)
        .await
        .expect("connect to PostgreSQL + PostGIS and run migrations")
}

async fn get_reviews_page(app: axum::Router, uri: &str) -> (StatusCode, Value) {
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
    let body: Value = serde_json::from_slice(&bytes).expect("parse JSON response");
    (status, body)
}

#[tokio::test]
async fn get_place_reviews_returns_paginated_items_with_network_flag_and_sources() {
    let pool = setup_test_pool().await;

    let (status_p0, page_0) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/dl-banh-mi-xiu-mai-bh/reviews?offset=0&limit=1",
    )
    .await;

    assert_eq!(status_p0, StatusCode::OK);
    assert_eq!(page_0["place_id"], "dl-banh-mi-xiu-mai-bh");
    assert!(page_0.get("offset").is_none());
    assert!(page_0.get("limit").is_none());
    assert_eq!(page_0["total_count"], 2);
    assert_eq!(page_0["has_more"], true);
    assert_eq!(page_0["requires_network"], true);

    let items_0 = page_0["items"].as_array().expect("items array on page 0");
    assert_eq!(items_0.len(), 1);

    let first_item = &items_0[0];
    assert_eq!(first_item["review_id"], "rev-dl-bm-1");
    assert_eq!(
        first_item["source_url"],
        "https://www.tiktok.com/@dalatangi/video/731001"
    );
    assert_eq!(first_item["attribution"], "@dalatangi (TikTok)");
    assert_eq!(first_item["verification_status"], "unverified");
    assert!(
        !first_item["cleaned_summary"]
            .as_str()
            .unwrap_or("")
            .is_empty(),
        "expected cleaned_summary from ReviewChunk"
    );
    assert_eq!(
        first_item["highlighted_foods"]
            .as_array()
            .expect("highlighted_foods"),
        &vec![Value::String(
            "Bánh mì xíu mại chén, sữa đậu nành nóng".to_string()
        )]
    );
    assert!(
        !first_item["cost_tips"]
            .as_array()
            .expect("cost_tips")
            .is_empty()
    );

    let (status_p1, page_1) = get_reviews_page(
        backend::build_router(pool),
        "/api/places/dl-banh-mi-xiu-mai-bh/reviews?offset=1&limit=1",
    )
    .await;

    assert_eq!(status_p1, StatusCode::OK);
    assert_eq!(page_1["total_count"], 2);
    assert_eq!(page_1["has_more"], false);
    assert_eq!(page_1["requires_network"], true);

    let items_1 = page_1["items"].as_array().expect("items array on page 1");
    assert_eq!(items_1.len(), 1);
    assert_eq!(items_1[0]["review_id"], "rev-dl-bm-2");
    assert_eq!(
        items_1[0]["source_url"],
        "https://www.youtube.com/watch?v=dlbm002"
    );
    assert_eq!(items_1[0]["attribution"], "Ẩm Thực Đà Lạt (YouTube)");
}

async fn reset_test_destination(pool: &sqlx::PgPool, destination_id: &str) {
    cleanup_test_destination(pool, destination_id).await;
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Test Province City', 'Test Province', ST_SetSRID(ST_MakePoint(108.0, 12.0), 4326)::geography)",
    )
    .bind(destination_id)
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

#[tokio::test]
async fn get_place_reviews_preserves_stable_ordering_and_clamps_limit() {
    let pool = setup_test_pool().await;
    let test_dest = "test-reviews-paging-order";
    reset_test_destination(&pool, test_dest).await;

    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) \
         VALUES ('trp-place-5', $1, 'Quán Mì Quảng', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.01, 12.01), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert test place");

    sqlx::query(
        "INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified) VALUES \
         ('rev-p-1', 'trp-place-5', 'https://www.tiktok.com/@a/video/1', '@a (TikTok)', FALSE), \
         ('rev-p-2', 'trp-place-5', 'https://www.youtube.com/watch?v=2', 'Channel B (YouTube)', TRUE), \
         ('rev-p-3', 'trp-place-5', 'https://www.tiktok.com/@c/video/3', '@c (TikTok)', FALSE), \
         ('rev-p-4', 'trp-place-5', 'https://www.youtube.com/watch?v=4', 'Channel D (YouTube)', TRUE), \
         ('rev-p-5', 'trp-place-5', 'https://www.tiktok.com/@e/video/5', '@e (TikTok)', FALSE)",
    )
    .execute(&pool)
    .await
    .expect("insert 5 reviews");

    sqlx::query(
        "INSERT INTO review_chunks (chunk_id, review_id, place_id, chunk_index, cleaned_text, content_hash, highlight_food, cost_tip, is_verified) VALUES \
         ('chk-p-1', 'rev-p-1', 'trp-place-5', 0, 'Tô mì đậm vị #ngon', 'hp1', 'Mì Quảng gà', '40.000 VND', FALSE), \
         ('chk-p-2', 'rev-p-2', 'trp-place-5', 0, 'Nước dùng thanh ngọt.', 'hp2', 'Mì Quảng sườn', '45.000 VND', TRUE), \
         ('chk-p-3', 'rev-p-3', 'trp-place-5', 0, 'Bánh tráng giòn.', 'hp3', NULL, NULL, FALSE), \
         ('chk-p-4', 'rev-p-4', 'trp-place-5', 0, 'Rau sống tươi sạch.', 'hp4', NULL, 'Đi sớm buổi sáng', TRUE), \
         ('chk-p-5', 'rev-p-5', 'trp-place-5', 0, 'Phục vụ nhanh.', 'hp5', NULL, NULL, FALSE)",
    )
    .execute(&pool)
    .await
    .expect("insert 5 chunks");

    let (_, p0) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trp-place-5/reviews?offset=0&limit=2",
    )
    .await;
    let (_, p1) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trp-place-5/reviews?offset=2&limit=2",
    )
    .await;
    let (_, p2) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trp-place-5/reviews?offset=4&limit=2",
    )
    .await;
    let (_, p_past_end) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trp-place-5/reviews?offset=10&limit=2",
    )
    .await;
    let (_, p_clamped_high) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trp-place-5/reviews?offset=0&limit=100",
    )
    .await;
    let (_, p_clamped_low) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trp-place-5/reviews?offset=0&limit=0",
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(p0["has_more"], true);
    assert_eq!(p1["has_more"], true);
    assert_eq!(p2["has_more"], false);
    assert_eq!(p0["total_count"], 5);

    let paged_ids: Vec<&str> = p0["items"]
        .as_array()
        .unwrap()
        .iter()
        .chain(p1["items"].as_array().unwrap().iter())
        .chain(p2["items"].as_array().unwrap().iter())
        .map(|item| item["review_id"].as_str().unwrap())
        .collect();

    let full_ids: Vec<&str> = p_clamped_high["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|item| item["review_id"].as_str().unwrap())
        .collect();

    assert_eq!(paged_ids.len(), 5);
    assert_eq!(paged_ids, full_ids);
    // Verified reviews come first, sorted deterministically by review_id ASC.
    assert_eq!(
        paged_ids,
        vec!["rev-p-2", "rev-p-4", "rev-p-1", "rev-p-3", "rev-p-5"]
    );
    assert_eq!(p_clamped_high["items"].as_array().unwrap().len(), 5);
    assert_eq!(p_clamped_high["has_more"], false);
    assert_eq!(p_clamped_low["items"].as_array().unwrap().len(), 1);
    assert_eq!(p_clamped_low["has_more"], true);
    assert_eq!(p_past_end["items"].as_array().unwrap().len(), 0);
    assert_eq!(p_past_end["has_more"], false);
    assert_eq!(p_past_end["total_count"], 5);
    assert_eq!(p0["items"][0]["verification_status"], "verified");
    assert_eq!(p1["items"][0]["verification_status"], "unverified");
}

#[tokio::test]
async fn get_place_reviews_returns_404_for_unknown_place_and_empty_page_when_place_has_zero_reviews()
 {
    let pool = setup_test_pool().await;
    let test_dest = "test-reviews-empty-place";
    reset_test_destination(&pool, test_dest).await;

    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) \
         VALUES ('trp-empty-place', $1, 'Công Viên Yên Tĩnh', 'sightseeing', 'saving', 0, 45, ST_SetSRID(ST_MakePoint(108.02, 12.02), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert empty place");

    let (unknown_status, unknown_body) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/non-existent-place/reviews",
    )
    .await;

    let (empty_status, empty_body) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trp-empty-place/reviews",
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(unknown_status, StatusCode::NOT_FOUND);
    assert_eq!(unknown_body["error"], "not_found");

    assert_eq!(empty_status, StatusCode::OK);
    assert_eq!(empty_body["place_id"], "trp-empty-place");
    assert!(empty_body.get("offset").is_none());
    assert!(empty_body.get("limit").is_none());
    assert_eq!(empty_body["total_count"], 0);
    assert_eq!(empty_body["has_more"], false);
    assert_eq!(empty_body["requires_network"], true);
    assert_eq!(empty_body["items"].as_array().unwrap().len(), 0);
}

#[tokio::test]
async fn get_place_reviews_excludes_chunkless_orphan_reviews_even_if_marked_verified() {
    let pool = setup_test_pool().await;
    let test_dest = "test-reviews-chunkless";
    reset_test_destination(&pool, test_dest).await;

    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) \
         VALUES ('trc-place', $1, 'Quán Test Chunkless', 'eating', 'saving', 35000, 40, ST_SetSRID(ST_MakePoint(108.03, 12.03), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert place");

    // One chunkless review marked TRUE and one valid review with a chunk.
    sqlx::query(
        "INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified) VALUES \
         ('rev-trc-orphan', 'trc-place', 'https://www.youtube.com/watch?v=orphan', 'Orphan Channel', TRUE), \
         ('rev-trc-valid', 'trc-place', 'https://www.tiktok.com/@valid/video/1', '@valid (TikTok)', FALSE)",
    )
    .execute(&pool)
    .await
    .expect("insert reviews");

    sqlx::query(
        "INSERT INTO review_chunks (chunk_id, review_id, place_id, chunk_index, cleaned_text, content_hash, is_verified) VALUES \
         ('chk-trc-valid', 'rev-trc-valid', 'trc-place', 0, 'Món ăn nóng hổi.', 'trc-h1', FALSE)",
    )
    .execute(&pool)
    .await
    .expect("insert valid chunk");

    let (status, body) = get_reviews_page(
        backend::build_router(pool.clone()),
        "/api/places/trc-place/reviews?offset=0&limit=10",
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["total_count"], 1);
    let items = body["items"].as_array().expect("items");
    assert_eq!(items.len(), 1);
    assert_eq!(items[0]["review_id"], "rev-trc-valid");
    assert_eq!(items[0]["verification_status"], "unverified");
}
