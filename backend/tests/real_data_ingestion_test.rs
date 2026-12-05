use axum::routing::get;
use axum::{Json, Router};
use serde_json::json;

async fn spawn_mock_server(router: Router) -> String {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0")
        .await
        .expect("bind mock server");
    let addr = listener.local_addr().expect("mock local_addr");
    tokio::spawn(async move {
        axum::serve(listener, router).await.expect("serve mock");
    });
    format!("http://{addr}")
}

#[test]
fn opening_hours_are_not_read_as_a_price() {
    use backend::domain::PlaceType;
    use backend::ingestion::classify_budget_tier;
    let hours = classify_budget_tier(
        PlaceType::Eating,
        None,
        None,
        None,
        None,
        "Quán mở cửa tham khảo Mo-Su 09:00-14:15,16:30-21:15.",
    );
    assert_eq!(hours.est_cost, None);
    let stated = classify_budget_tier(PlaceType::Eating, None, None, None, None, "Giá 35.000 VND.");
    assert_eq!(stated.est_cost, Some(35_000));
}

async fn reset_destination(pool: &sqlx::PgPool, destination_id: &str) {
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(destination_id)
        .execute(pool)
        .await
        .expect("cleanup test destination");
}

#[tokio::test(flavor = "multi_thread")]
async fn youtube_worker_places_records_at_the_requested_destination_centre() {
    let pool = backend::connect_and_migrate(5).await.expect("connect db");
    let dest_id = "test-yt-centre-can-tho";
    reset_destination(&pool, dest_id).await;
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Test YT Centre Cần Thơ', 'Cần Thơ', ST_SetSRID(ST_MakePoint(105.7469, 10.0452), 4326)::geography)",
    )
    .bind(dest_id)
    .execute(&pool)
    .await
    .expect("insert destination");

    let base_url = spawn_mock_server(Router::new().route(
        "/yt/search",
        get(|| async {
            Json(json!({ "items": [{
                "id": { "videoId": "yt_ct_001" },
                "snippet": {
                    "title": "Chợ Nổi Cái Răng - Review",
                    "description": "Đi chợ nổi lúc 5h sáng.",
                    "channelTitle": "Miền Tây Ơi"
                }
            }]}))
        }),
    ))
    .await;

    let database_url =
        std::env::var("DATABASE_URL").unwrap_or_else(|_| backend::DEFAULT_DATABASE_URL.to_string());
    let output = std::process::Command::new(env!("CARGO_BIN_EXE_ingestion_worker"))
        .env("DATABASE_URL", database_url)
        .env("YOUTUBE_API_KEY", "test-key")
        .env("YOUTUBE_API_BASE_URL", format!("{base_url}/yt"))
        .args([
            "--once",
            "--youtube-query",
            "chợ nổi",
            "--destination",
            dest_id,
        ])
        .output()
        .expect("run ingestion_worker");
    assert!(
        output.status.success(),
        "worker failed: stdout={} stderr={}",
        String::from_utf8_lossy(&output.stdout),
        String::from_utf8_lossy(&output.stderr)
    );

    let (lat, lng): (f64, f64) = sqlx::query_as(
        "SELECT ST_Y(coords::geometry), ST_X(coords::geometry) FROM places WHERE destination_id = $1",
    )
    .bind(dest_id)
    .fetch_one(&pool)
    .await
    .expect("youtube place stored under the requested destination");
    reset_destination(&pool, dest_id).await;

    assert!((lat - 10.0452).abs() < 1e-6, "lat {lat}");
    assert!((lng - 105.7469).abs() < 1e-6, "lng {lng}");
}

async fn call(
    pool: &sqlx::PgPool,
    method: &str,
    uri: &str,
    body: Option<serde_json::Value>,
) -> serde_json::Value {
    use http_body_util::BodyExt;
    use tower::ServiceExt;
    let request = axum::http::Request::builder()
        .method(method)
        .uri(uri)
        .header("content-type", "application/json")
        .body(body.map_or_else(axum::body::Body::empty, |b| {
            axum::body::Body::from(b.to_string())
        }))
        .expect("build request");
    let response = backend::build_router(pool.clone())
        .oneshot(request)
        .await
        .expect("execute request");
    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("body")
        .to_bytes();
    let json: serde_json::Value = serde_json::from_slice(&bytes).expect("parse JSON");
    assert!(status.is_success(), "{uri}: {status} {json}");
    json
}

#[tokio::test(flavor = "multi_thread")]
async fn osm_places_keep_unknown_prices_unknown_and_replace_sample_places_in_itineraries() {
    use backend::ingestion::{OsmOverpassConnector, ingest_from_connector};

    let pool = backend::connect_and_migrate(5).await.expect("connect db");
    let dest_id = "test-osm-real";
    reset_destination(&pool, dest_id).await;
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Test OSM Real', 'Lâm Đồng', ST_SetSRID(ST_MakePoint(108.44, 11.94), 4326)::geography)",
    )
    .bind(dest_id)
    .execute(&pool)
    .await
    .expect("insert destination");
    // A sample Place with the same name and coordinates as a real OSM Place must not absorb it.
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, \
         price_min, price_max, avg_duration_mins, coords, is_sample) \
         VALUES ('test-osm-real-sample-ho', $1, 'Hồ Thử Nghiệm', 'sightseeing', 'saving', 0, 0, 0, 60, \
         ST_SetSRID(ST_MakePoint(108.4400, 11.9400), 4326)::geography, TRUE)",
    )
    .bind(dest_id)
    .execute(&pool)
    .await
    .expect("insert sample place");

    let element = |id: i64, lat: f64, lon: f64, tags: serde_json::Value| json!({ "type": "node", "id": id, "lat": lat, "lon": lon, "tags": tags });
    let elements = json!({ "elements": [
        element(9_000_000_001, 11.9400, 108.4400, json!({ "name": "Hồ Thử Nghiệm", "tourism": "attraction", "fee": "no" })),
        element(9_000_000_002, 11.9410, 108.4410, json!({ "name": "Quán Bánh Căn Thử", "amenity": "restaurant", "fee": "no" })),
        element(9_000_000_003, 11.9420, 108.4420, json!({ "name": "Cà Phê Thử", "amenity": "cafe" })),
        element(9_000_000_004, 11.9430, 108.4430, json!({ "name": "Nhà Nghỉ Thử", "tourism": "guest_house" })),
        element(9_000_000_005, 11.9440, 108.4440, json!({ "name": "Khách Sạn Thử", "tourism": "hotel", "stars": "4" })),
        element(9_000_000_006, 11.9450, 108.4450, json!({ "name": "Vườn Thử", "tourism": "attraction" })),
        // Same generic name far apart: two different OSM Places.
        element(9_000_000_007, 11.9300, 108.4300, json!({ "name": "Bánh Tráng Nướng", "amenity": "restaurant" })),
        element(9_000_000_008, 11.9500, 108.4300, json!({ "name": "Bánh Tráng Nướng", "amenity": "restaurant" })),
        // The same Place mapped twice (node + way) a few metres apart merges.
        element(9_000_000_009, 11.9350, 108.4350, json!({ "name": "Ga Thử", "tourism": "attraction" })),
        json!({ "type": "way", "id": 9_000_000_010_i64, "center": { "lat": 11.9351, "lon": 108.4351 }, "tags": { "name": "Ga Thử", "tourism": "attraction" } }),
    ]});
    let base_url = spawn_mock_server(Router::new().route(
        "/overpass",
        axum::routing::post(move || {
            let elements = elements.clone();
            async move { Json(elements) }
        }),
    ))
    .await;
    let osm = OsmOverpassConnector::new(
        format!("{base_url}/overpass"),
        "TravelAppTest/0.1",
        dest_id,
        None,
        "[out:json];",
    );
    let report = ingest_from_connector(&pool, &osm)
        .await
        .expect("ingest OSM");
    assert_eq!(report.places_inserted, 9, "{report:?}");
    assert_eq!(report.places_deduplicated, 1, "{report:?}");

    let page = call(
        &pool,
        "GET",
        &format!("/api/destinations/{dest_id}/places?limit=50"),
        None,
    )
    .await;
    let places = page["items"].as_array().expect("items");
    let by_name = |name: &str| {
        places
            .iter()
            .find(|p| p["name"] == name && p["is_sample"] == false)
            .unwrap_or_else(|| panic!("real place {name} in {page}"))
    };
    assert!(
        by_name("Quán Bánh Căn Thử").get("est_cost").is_none(),
        "fee=no on a restaurant is not a free meal"
    );
    let cafe = by_name("Cà Phê Thử");
    for field in ["est_cost", "price_min", "price_max"] {
        assert!(
            cafe.get(field).is_none(),
            "unknown {field} must be omitted: {cafe}"
        );
    }
    assert!(cafe["budget_tier"].is_string());
    let lake = by_name("Hồ Thử Nghiệm");
    assert_eq!(lake["price_min"], 0);
    assert_eq!(lake["price_max"], 0);
    assert_eq!(by_name("Nhà Nghỉ Thử")["budget_tier"], "saving");
    assert_eq!(by_name("Khách Sạn Thử")["budget_tier"], "comfort");
    // OSM states no visit duration: the ingestion default is flagged as a general estimate.
    assert_eq!(cafe["duration_is_estimate"], true, "{cafe}");

    // OSM records are attribution, not videos: the Video feed stays empty here.
    let feed = call(
        &pool,
        "GET",
        &format!("/api/destinations/{dest_id}/reviews?limit=50"),
        None,
    )
    .await;
    assert_eq!(feed["total_count"], 0, "{feed}");

    for budget_mode in ["saving", "comfort"] {
        let itinerary = call(
            &pool,
            "POST",
            "/api/itineraries/generate",
            Some(json!({
                "destination_id": dest_id,
                "days": 1,
                "travelers": 2,
                "budget_mode": budget_mode,
                "preferences": []
            })),
        )
        .await;
        let mut unknown_prices = 0;
        for day in itinerary["days"].as_array().expect("days") {
            for item in day["items"].as_array().expect("items") {
                assert_eq!(item["is_sample"], false, "real Places only: {item}");
                assert_eq!(item["duration_is_estimate"], true, "{item}");
                unknown_prices += usize::from(item.get("est_cost").is_none());
            }
        }
        assert!(unknown_prices > 0);
        let label = itinerary["cost_label"].as_str().expect("cost_label");
        assert!(
            label.contains(&format!("Chưa gồm {unknown_prices} địa điểm chưa rõ giá")),
            "{label}"
        );
    }
    reset_destination(&pool, dest_id).await;
}
