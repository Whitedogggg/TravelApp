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

async fn reset_test_destination(
    pool: &sqlx::PgPool,
    destination_id: &str,
    name: &str,
    center_lat: f64,
    center_lng: f64,
) {
    cleanup_test_destination(pool, destination_id).await;
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, $2, 'Test Province', ST_SetSRID(ST_MakePoint($3, $4), 4326)::geography)",
    )
    .bind(destination_id)
    .bind(name)
    .bind(center_lng)
    .bind(center_lat)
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
async fn post_generate_filters_places_by_postgis_radius_and_center_using_db_coords_only() {
    let pool = setup_test_pool().await;
    let test_dest = "test-postgis-radius";
    reset_test_destination(&pool, test_dest, "Test PostGIS City", 12.0000, 108.0000).await;

    // Near Destination center (~0.5 - 1.2 km away) vs far zone (~22 km away).
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ('tpr-near-sight', $1, 'Hồ Trung Tâm', 'sightseeing', 'saving', 0, 60, ST_SetSRID(ST_MakePoint(108.0040, 12.0040), 4326)::geography, '{}'), \
         ('tpr-near-eat', $1, 'Quán Gần Trung Tâm', 'eating', 'saving', 40000, 45, ST_SetSRID(ST_MakePoint(108.0080, 12.0050), 4326)::geography, '{}'), \
         ('tpr-far-sight', $1, 'Đỉnh Núi Xa', 'sightseeing', 'saving', 0, 90, ST_SetSRID(ST_MakePoint(108.1500, 12.1500), 4326)::geography, '{}'), \
         ('tpr-far-eat', $1, 'Quán Đồi Xa', 'eating', 'saving', 45000, 50, ST_SetSRID(ST_MakePoint(108.1530, 12.1520), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert test places");

    // 1) Radius around Destination center excludes far places.
    let (near_status, near_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": test_dest,
            "days": 1,
            "budget_mode": "saving",
            "preferences": [],
            "radius_km": 5.0
        }),
    )
    .await;

    // 2) Radius around explicit center_lat / center_lng selects only far cluster places.
    let (far_status, far_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": test_dest,
            "days": 1,
            "budget_mode": "saving",
            "preferences": [],
            "radius_km": 5.0,
            "center_lat": 12.1510,
            "center_lng": 108.1515
        }),
    )
    .await;

    // 3) Invalid radius and incomplete center coords return 400 Bad Request; zero matches return 404.
    let (bad_radius_status, _) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": test_dest,
            "days": 1,
            "budget_mode": "saving",
            "radius_km": 0.0
        }),
    )
    .await;

    let (half_center_status, _) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": test_dest,
            "days": 1,
            "budget_mode": "saving",
            "center_lat": 12.0
        }),
    )
    .await;

    let (empty_radius_status, _) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": test_dest,
            "days": 1,
            "budget_mode": "saving",
            "radius_km": 0.05
        }),
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(near_status, StatusCode::OK);
    let near_items = near_body["days"][0]["items"].as_array().unwrap();
    let near_ids: Vec<&str> = near_items
        .iter()
        .map(|item| item["place_id"].as_str().unwrap())
        .collect();
    assert_eq!(near_ids, vec!["tpr-near-sight", "tpr-near-eat"]);

    assert_eq!(far_status, StatusCode::OK);
    let far_items = far_body["days"][0]["items"].as_array().unwrap();
    let far_ids: Vec<&str> = far_items
        .iter()
        .map(|item| item["place_id"].as_str().unwrap())
        .collect();
    assert_eq!(far_ids, vec!["tpr-far-sight", "tpr-far-eat"]);

    assert_eq!(bad_radius_status, StatusCode::BAD_REQUEST);
    assert_eq!(half_center_status, StatusCode::BAD_REQUEST);
    assert_eq!(empty_radius_status, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn post_generate_filters_by_place_types_and_budget_tiers_while_honoring_budget_mode() {
    let pool = setup_test_pool().await;

    // 1) Filter strictly by place_types = ["eating", "cafe"].
    let (types_status, types_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food"],
            "place_types": ["eating", "cafe"]
        }),
    )
    .await;
    assert_eq!(types_status, StatusCode::OK);
    let type_items = types_body["days"][0]["items"].as_array().unwrap();
    assert_eq!(type_items.len(), 3);
    for item in type_items {
        let pt = item["place_type"].as_str().unwrap();
        assert!(
            matches!(pt, "eating" | "cafe"),
            "unexpected place_type {pt} when filtered to eating+cafe"
        );
    }

    // 2) Filter by budget_tiers = ["moderate"] under budget_mode = "saving" (no conflation).
    let (tier_status, tier_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": [],
            "budget_tiers": ["moderate"]
        }),
    )
    .await;
    assert_eq!(tier_status, StatusCode::OK);
    assert_eq!(tier_body["budget_mode"], "saving");
    let tier_items = tier_body["days"][0]["items"].as_array().unwrap();
    assert!(!tier_items.is_empty());
    for item in tier_items {
        assert_eq!(item["budget_tier"], "moderate");
    }

    // 3) Under shared budget_tiers = ["moderate", "comfort"], saving vs comfort BudgetMode still differs materially.
    let (saving_status, saving_body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food"],
            "budget_tiers": ["moderate", "comfort"]
        }),
    )
    .await;
    let (comfort_status, comfort_body) = post_generate(
        backend::build_router(pool),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "comfort",
            "preferences": ["good_food"],
            "budget_tiers": ["moderate", "comfort"]
        }),
    )
    .await;
    assert_eq!(saving_status, StatusCode::OK);
    assert_eq!(comfort_status, StatusCode::OK);
    assert!(
        comfort_body["total_est_cost"].as_i64().unwrap()
            > saving_body["total_est_cost"].as_i64().unwrap(),
        "comfort BudgetMode must yield higher total than saving BudgetMode even within same budget_tiers filter"
    );
}

#[tokio::test]
async fn post_generate_clusters_nearby_places_per_day_and_orders_stops_without_zigzag() {
    let pool = setup_test_pool().await;
    let test_dest = "test-spatial-cluster";
    reset_test_destination(&pool, test_dest, "Test Cluster City", 12.0000, 108.0000).await;

    // Two distinct spatial clusters ~15.5 km apart:
    // South cluster (~12.00, 108.00) and North cluster (~12.10, 108.10).
    // Give North eating/cafe comfort-tier so without clustering, comfort mode would zig-zag across town.
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, avg_duration_mins, coords, tags) VALUES \
         ('sc-south-sight', $1, 'Hồ Nam', 'sightseeing', 'moderate', 50000, 75, ST_SetSRID(ST_MakePoint(108.0010, 12.0010), 4326)::geography, '{}'), \
         ('sc-south-eat-1', $1, 'Cơm Nam 1', 'eating', 'moderate', 100000, 60, ST_SetSRID(ST_MakePoint(108.0025, 12.0015), 4326)::geography, '{}'), \
         ('sc-south-eat-2', $1, 'Cơm Nam 2', 'eating', 'moderate', 110000, 60, ST_SetSRID(ST_MakePoint(108.0035, 12.0020), 4326)::geography, '{}'), \
         ('sc-south-cafe',  $1, 'Cà Phê Nam', 'cafe', 'moderate', 60000, 60, ST_SetSRID(ST_MakePoint(108.0030, 12.0018), 4326)::geography, '{}'), \
         ('sc-south-lodge', $1, 'Khách Sạn Nam', 'lodging', 'moderate', 450000, 480, ST_SetSRID(ST_MakePoint(108.0005, 12.0005), 4326)::geography, '{}'), \
         ('sc-north-sight', $1, 'Đồi Bắc', 'sightseeing', 'moderate', 50000, 75, ST_SetSRID(ST_MakePoint(108.1010, 12.1010), 4326)::geography, '{}'), \
         ('sc-north-eat-1', $1, 'Nhà Hàng Bắc 1', 'eating', 'comfort', 220000, 75, ST_SetSRID(ST_MakePoint(108.1025, 12.1015), 4326)::geography, '{}'), \
         ('sc-north-eat-2', $1, 'Nhà Hàng Bắc 2', 'eating', 'moderate', 120000, 60, ST_SetSRID(ST_MakePoint(108.1035, 12.1020), 4326)::geography, '{}'), \
         ('sc-north-cafe',  $1, 'Cà Phê Bắc', 'cafe', 'comfort', 90000, 75, ST_SetSRID(ST_MakePoint(108.1030, 12.1018), 4326)::geography, '{}')",
    )
    .bind(test_dest)
    .execute(&pool)
    .await
    .expect("insert clustered test places");

    let (status, body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": test_dest,
            "days": 2,
            "budget_mode": "comfort",
            "preferences": []
        }),
    )
    .await;

    cleanup_test_destination(&pool, test_dest).await;

    assert_eq!(status, StatusCode::OK);
    let days = body["days"].as_array().expect("days array");
    assert_eq!(days.len(), 2);

    // Within each day, daytime stops (excluding night lodging return) must share one spatial cluster.
    let mut day_clusters = Vec::new();
    for day in days {
        let items = day["items"].as_array().expect("items");
        assert!(items.len() >= 4);

        // Verify sequential ordering 1..N and distance_from_prev_km rules.
        for (idx, item) in items.iter().enumerate() {
            assert_eq!(item["order"].as_u64(), Some((idx + 1) as u64));
            assert!(item["avg_duration_mins"].as_i64().unwrap() > 0);
            assert!(
                item.get("cluster_id").and_then(Value::as_i64).is_some(),
                "expected PostGIS cluster_id on item {item:?}"
            );
            if idx == 0 {
                assert!(item.get("distance_from_prev_km").is_none());
            } else {
                assert!(
                    item.get("distance_from_prev_km")
                        .and_then(Value::as_f64)
                        .is_some(),
                    "expected distance_from_prev_km on consecutive stop {item:?}"
                );
            }
        }

        let daytime_clusters: std::collections::HashSet<i64> = items
            .iter()
            .filter(|item| item["time_slot"] != "night")
            .map(|item| item["cluster_id"].as_i64().unwrap())
            .collect();
        assert_eq!(
            daytime_clusters.len(),
            1,
            "daytime stops in a day should belong to the same spatial cluster, got items: {items:?}"
        );
        day_clusters.push(*daytime_clusters.iter().next().unwrap());

        for item in items.iter().skip(1).filter(|i| i["time_slot"] != "night") {
            let hop_km = item["distance_from_prev_km"].as_f64().unwrap();
            assert!(
                hop_km < 2.0,
                "expected compact intra-cluster hop (<2 km), got {hop_km} km for {item:?}"
            );
        }
    }

    assert_ne!(
        day_clusters[0], day_clusters[1],
        "day 1 and day 2 should cover different spatial clusters instead of repeating one cluster"
    );
}

#[tokio::test]
async fn post_generate_da_lat_radius_excludes_far_places_and_grounds_all_coords_and_durations() {
    let pool = setup_test_pool().await;
    let (status, body) = post_generate(
        backend::build_router(pool.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 2,
            "budget_mode": "saving",
            "preferences": ["nice_views"],
            "radius_km": 5.0
        }),
    )
    .await;

    assert_eq!(status, StatusCode::OK);
    let days = body["days"].as_array().unwrap();
    assert_eq!(days.len(), 2);

    for day in days {
        let items = day["items"].as_array().unwrap();
        for (idx, item) in items.iter().enumerate() {
            let place_id = item["place_id"].as_str().unwrap();
            assert_ne!(place_id, "dl-doi-che-cau-dat");
            assert_ne!(place_id, "dl-resort-ho-tuyen-lam");
            assert_eq!(item["order"].as_u64(), Some((idx + 1) as u64));

            let (db_lat, db_lng, db_duration): (f64, f64, i32) = sqlx::query_as(
                "SELECT ST_Y(coords::geometry), ST_X(coords::geometry), avg_duration_mins \
                 FROM places WHERE place_id = $1 AND destination_id = 'da-lat'",
            )
            .bind(place_id)
            .fetch_one(&pool)
            .await
            .expect("Place must exist in DB");

            assert!((item["lat"].as_f64().unwrap() - db_lat).abs() < 1e-6);
            assert!((item["lng"].as_f64().unwrap() - db_lng).abs() < 1e-6);
            assert_eq!(item["avg_duration_mins"].as_i64(), Some(db_duration as i64));
        }
    }
}
