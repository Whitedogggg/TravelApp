use std::sync::{Arc, Mutex};

use axum::body::Body;
use axum::http::{HeaderMap, Request, StatusCode};
use axum::response::{Html, IntoResponse};
use axum::routing::{get, post};
use axum::{Json, Router};
use backend::domain::{BudgetTier, PlaceType};
use backend::ingestion::{
    CuratedPermittedFeedConnector, IngestionError, OsmOverpassConnector, PermittedSourceConnector,
    SourceKind, YouTubeDataApiConnector, classify_budget_tier, classify_place_type,
    clean_and_extract_chunk, compute_content_hash, ingest_from_connector, normalize_destination,
};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

#[tokio::test]
async fn slice_1_permitted_feed_accepts_curated_sources_and_rejects_unpermitted_raw_html() {
    let valid_json = r#"[
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=valid001",
            "attribution": "Vietnam Food Guide (YouTube)",
            "is_verified": true,
            "destination": "Đà Lạt",
            "province": "Lâm Đồng",
            "place_name": "Quán Bánh Căn Cô Năm",
            "place_type_hint": "eating",
            "est_cost": 35000,
            "avg_duration_mins": 40,
            "lat": 11.9412,
            "lng": 108.4391,
            "tags": ["good_food", "local"],
            "raw_text": "Bánh căn nóng giòn, giá 35.000 VND. #dalat #food"
        }
    ]"#;

    let connector = CuratedPermittedFeedConnector::from_json_str("test-feed", valid_json)
        .expect("parse valid permitted feed");
    assert_eq!(connector.source_kind(), SourceKind::CuratedPermittedFeed);
    let records = connector
        .fetch_records()
        .await
        .expect("fetch valid records");
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].place_name, "Quán Bánh Căn Cô Năm");
    assert!(records[0].is_verified);

    let unpermitted_json = r#"[
        {
            "source_kind": "raw_html",
            "source_url": "https://example.com/page.html",
            "attribution": "Unpermitted Crawl",
            "is_verified": false,
            "destination": "Đà Lạt",
            "place_name": "Some Place",
            "lat": 11.94,
            "lng": 108.43,
            "raw_text": "<html><body>raw html</body></html>"
        }
    ]"#;

    let rejected = CuratedPermittedFeedConnector::from_json_str("bad-feed", unpermitted_json)
        .expect("feed parses before policy validation")
        .fetch_records()
        .await;
    assert!(
        matches!(rejected, Err(IngestionError::RejectedUnpermittedSource(_))),
        "expected unpermitted raw_html source to be rejected, got {rejected:?}"
    );
}

#[test]
fn slice_2_normalizes_destination_classifies_place_and_budget_and_extracts_tips() {
    let d1 = normalize_destination("Đà Lạt", None, 11.94, 108.43).expect("da lat");
    let d2 = normalize_destination("Da Lat", None, 11.94, 108.43).expect("da lat ascii");
    let d3 = normalize_destination("Thành phố Đà Lạt", Some("Lâm Đồng"), 11.94, 108.43)
        .expect("tp da lat");
    assert_eq!(d1.destination_id, "da-lat");
    assert_eq!(d2.destination_id, "da-lat");
    assert_eq!(d3.destination_id, "da-lat");
    assert_eq!(d2.name, "Đà Lạt");
    assert_eq!(d2.province, "Lâm Đồng");

    let dn = normalize_destination("Thành phố Đà Nẵng", None, 16.05, 108.20).expect("da nang");
    assert_eq!(dn.destination_id, "da-nang");
    assert_eq!(dn.name, "Đà Nẵng");

    assert_eq!(
        classify_place_type(None, "Tiệm Cà Phê Mây Chiều", "", &[]),
        PlaceType::Cafe
    );
    assert_eq!(
        classify_place_type(None, "Quán Bánh Căn Cô Năm", "", &[]),
        PlaceType::Eating
    );
    assert_eq!(
        classify_place_type(Some("homestay"), "Nhà Gỗ Thông Reo", "", &[]),
        PlaceType::Lodging
    );
    assert_eq!(
        classify_place_type(None, "Thác Datanla", "", &[]),
        PlaceType::Sightseeing
    );

    let saving_eat = classify_budget_tier(
        PlaceType::Eating,
        None,
        None,
        None,
        None,
        "Một phần chỉ khoảng 30.000-45.000 VND cho bữa sáng.",
    );
    assert_eq!(saving_eat.budget_tier, BudgetTier::Saving);
    assert_eq!(saving_eat.price_min, Some(30_000));
    assert_eq!(saving_eat.price_max, Some(45_000));
    assert_eq!(saving_eat.est_cost, Some(37_500));

    let comfort_lodge = classify_budget_tier(
        PlaceType::Lodging,
        None,
        Some(1_600_000),
        None,
        None,
        "Resort ven hồ yên tĩnh.",
    );
    assert_eq!(comfort_lodge.budget_tier, BudgetTier::Comfort);

    let raw = "  Bánh căn nóng giòn, nên gọi bánh căn trứng cút chấm mắm nêm. Giá khoảng 35.000 VND/phần. Đi buổi sáng trước 8h quán ít đông và ngồi rất thoáng.  #dalat #review  ";
    let chunk = clean_and_extract_chunk(raw, PlaceType::Eating, None, None, None);
    assert!(!chunk.cleaned_text.contains("#dalat"));
    assert!(!chunk.cleaned_text.contains("#review"));
    assert_eq!(
        chunk.content_hash,
        compute_content_hash(&chunk.cleaned_text)
    );
    assert_eq!(
        chunk.content_hash,
        compute_content_hash(&chunk.cleaned_text.to_uppercase())
    );
    assert!(
        chunk
            .highlight_food
            .as_deref()
            .is_some_and(|s| s.to_lowercase().contains("bánh căn"))
    );
    assert!(
        chunk
            .cost_tip
            .as_deref()
            .is_some_and(|s| s.contains("35.000 VND"))
    );
    assert!(
        chunk
            .experience_note
            .as_deref()
            .is_some_and(|s| s.to_lowercase().contains("buổi sáng"))
    );
}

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

#[tokio::test]
async fn slice_3_youtube_and_overpass_connectors_use_official_json_apis_and_reject_html() {
    let observed_ua: Arc<Mutex<Option<String>>> = Arc::new(Mutex::new(None));
    let ua_clone = Arc::clone(&observed_ua);

    let mock_router = Router::new()
        .route(
            "/youtube/search",
            get(|| async {
                Json(json!({
                    "items": [
                        {
                            "id": { "videoId": "yt_dl_001" },
                            "snippet": {
                                "title": "Bánh Căn Nhà Chung - Review Đà Lạt",
                                "description": "Quán bánh căn nóng giòn 40.000 VND. Nên đi trước 8h sáng. #dalat",
                                "channelTitle": "Ẩm Thực Cao Nguyên"
                            }
                        }
                    ]
                }))
            }),
        )
        .route(
            "/overpass",
            post(move |headers: HeaderMap| {
                let ua = headers
                    .get("user-agent")
                    .and_then(|v| v.to_str().ok())
                    .map(ToString::to_string);
                *ua_clone.lock().unwrap() = ua;
                async {
                    Json(json!({
                        "elements": [
                            {
                                "type": "node",
                                "id": 123456789_i64,
                                "lat": 16.0611,
                                "lon": 108.2275,
                                "tags": {
                                    "name": "Cầu Rồng Đà Nẵng",
                                    "tourism": "attraction",
                                    "fee": "no"
                                }
                            }
                        ]
                    }))
                }
            }),
        )
        .route(
            "/html-endpoint/search",
            get(|| async { (StatusCode::OK, Html("<!DOCTYPE html><html><body>blocked</body></html>")).into_response() }),
        );

    let base_url = spawn_mock_server(mock_router).await;

    let yt = YouTubeDataApiConnector::new(
        format!("{base_url}/youtube"),
        "test-api-key",
        "Bánh Căn Đà Lạt",
        "Đà Lạt",
        Some("Lâm Đồng".to_string()),
        11.9404,
        108.4383,
    );
    assert_eq!(yt.source_kind(), SourceKind::YouTubeDataApiV3);
    let yt_records = yt.fetch_records().await.expect("fetch mocked YouTube API");
    assert_eq!(yt_records.len(), 1);
    assert_eq!(
        yt_records[0].source_url,
        "https://www.youtube.com/watch?v=yt_dl_001"
    );
    assert_eq!(yt_records[0].attribution, "Ẩm Thực Cao Nguyên (YouTube)");
    assert_eq!(yt_records[0].place_name, "Bánh Căn Nhà Chung");
    assert!(yt_records[0].is_verified);

    let osm = OsmOverpassConnector::new(
        format!("{base_url}/overpass"),
        "TravelAppIngestionWorker/0.1 (+https://travelapp.example)",
        "Thành phố Đà Nẵng",
        None,
        "[out:json];node(around:1000,16.0544,108.2022)[tourism=attraction];out;",
    );
    assert_eq!(osm.source_kind(), SourceKind::OsmOverpass);
    let osm_records = osm
        .fetch_records()
        .await
        .expect("fetch mocked Overpass API");
    assert_eq!(osm_records.len(), 1);
    assert_eq!(
        osm_records[0].source_url,
        "https://www.openstreetmap.org/node/123456789"
    );
    assert!(
        osm_records[0]
            .attribution
            .contains("OpenStreetMap contributors"),
        "must preserve mandatory ODbL attribution"
    );
    assert!(
        observed_ua
            .lock()
            .unwrap()
            .as_deref()
            .is_some_and(|ua| ua.contains("TravelAppIngestionWorker")),
        "Overpass request must send custom User-Agent"
    );

    let html_yt = YouTubeDataApiConnector::new(
        format!("{base_url}/html-endpoint"),
        "test-api-key",
        "test",
        "Đà Lạt",
        None,
        11.9404,
        108.4383,
    );
    let err = html_yt.fetch_records().await.unwrap_err();
    assert!(
        matches!(err, IngestionError::RejectedUnpermittedSource(_)),
        "expected HTML response to be rejected as unpermitted, got {err:?}"
    );
}

async fn setup_test_pool() -> sqlx::PgPool {
    backend::connect_and_migrate(5)
        .await
        .expect("connect to PostgreSQL + PostGIS and run migrations")
}

async fn cleanup_test_destination(pool: &sqlx::PgPool, destination_id: &str) {
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(destination_id)
        .execute(pool)
        .await
        .expect("cleanup test destination");
}

#[tokio::test]
async fn slice_4_ingestion_deduplicates_across_runs_and_feeds_generate_without_blocking() {
    let pool = setup_test_pool().await;
    let test_dest_id = "test-ing-hoi-an";
    cleanup_test_destination(&pool, test_dest_id).await;

    let first_pass_json = json!([
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=ha_eat_1/",
            "attribution": "Hội An Foodies (YouTube)",
            "is_verified": true,
            "destination": "Thành phố test-ing-hoi-an",
            "province": "Quảng Nam",
            "place_name": "Bánh Mì Phượng Hội An",
            "place_type_hint": "eating",
            "est_cost": 35000,
            "avg_duration_mins": 35,
            "lat": 15.8789,
            "lng": 108.3324,
            "tags": ["good_food"],
            "raw_text": "Bánh mì giòn nhân đầy đặn, giá khoảng 35.000 VND. Đi buổi sáng ít phải xếp hàng. #hoian #food"
        },
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.openstreetmap.org/node/998877",
            "attribution": "© OpenStreetMap contributors (https://www.openstreetmap.org/copyright)",
            "is_verified": true,
            "destination": "test-ing-hoi-an",
            "province": "Quảng Nam",
            "place_name": "Chùa Cầu Hội An",
            "place_type_hint": "sightseeing",
            "est_cost": 0,
            "avg_duration_mins": 60,
            "lat": 15.8770,
            "lng": 108.3261,
            "tags": ["nice_views"],
            "raw_text": "Biểu tượng cổ kính bên sông Hoài, tham quan dạo bộ miễn phí."
        },
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=ha_cafe_1",
            "attribution": "Cà Phê Phố Cổ (YouTube)",
            "is_verified": false,
            "destination": "test-ing-hoi-an",
            "province": "Quảng Nam",
            "place_name": "Mót Hội An",
            "place_type_hint": "cafe",
            "est_cost": 20000,
            "avg_duration_mins": 30,
            "lat": 15.8774,
            "lng": 108.3282,
            "tags": ["rest"],
            "raw_text": "Trà thảo mộc thanh mát giá 20.000 VND."
        },
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=ha_lodge_1",
            "attribution": "Stay Hội An (YouTube)",
            "is_verified": true,
            "destination": "test-ing-hoi-an",
            "province": "Quảng Nam",
            "place_name": "Homestay Vườn Cau",
            "place_type_hint": "lodging",
            "est_cost": 320000,
            "avg_duration_mins": 480,
            "lat": 15.8810,
            "lng": 108.3350,
            "tags": ["rest", "less_travel"],
            "raw_text": "Phòng sạch sẽ yên tĩnh khoảng 320.000 VND/đêm."
        }
    ])
    .to_string();

    let connector1 = CuratedPermittedFeedConnector::from_json_str("pass-1", &first_pass_json)
        .expect("build pass-1 connector");
    let report1 = ingest_from_connector(&pool, &connector1)
        .await
        .expect("ingest pass-1");
    assert_eq!(report1.places_inserted, 4);
    assert_eq!(report1.chunks_inserted, 4);

    // Second pass: trailing-slash difference, near-duplicate Place name/coords, identical chunk text.
    let second_pass_json = json!([
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=ha_eat_1",
            "attribution": "Hội An Foodies (YouTube)",
            "is_verified": true,
            "destination": "TP. test-ing-hoi-an",
            "province": "Quảng Nam",
            "place_name": "Banh Mi Phuong Hoi An",
            "place_type_hint": "eating",
            "est_cost": 35000,
            "lat": 15.8791,
            "lng": 108.3325,
            "tags": ["local"],
            "raw_text": "Bánh mì giòn nhân đầy đặn, giá khoảng 35.000 VND. Đi buổi sáng ít phải xếp hàng. #vietnam"
        }
    ])
    .to_string();

    let connector2 = CuratedPermittedFeedConnector::from_json_str("pass-2", &second_pass_json)
        .expect("build pass-2 connector");
    let report2 = ingest_from_connector(&pool, &connector2)
        .await
        .expect("ingest pass-2");
    assert_eq!(report2.places_inserted, 0);
    assert_eq!(report2.places_deduplicated, 1);
    assert_eq!(report2.chunks_inserted, 0);
    assert_eq!(report2.chunks_deduplicated, 1);

    let place_count: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM places WHERE destination_id = $1")
            .bind(test_dest_id)
            .fetch_one(&pool)
            .await
            .unwrap();
    let review_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM reviews r JOIN places p ON p.place_id = r.place_id WHERE p.destination_id = $1",
    )
    .bind(test_dest_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    let chunk_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM review_chunks rc JOIN places p ON p.place_id = rc.place_id WHERE p.destination_id = $1",
    )
    .bind(test_dest_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert_eq!(place_count, 4);
    assert_eq!(review_count, 4);
    assert_eq!(chunk_count, 4);

    // Pre-indexed data is immediately usable by POST /api/itineraries/generate without ingestion in /generate.
    let app = backend::build_router(pool.clone());
    let response = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/api/itineraries/generate")
                .header("content-type", "application/json")
                .body(Body::from(
                    json!({
                        "destination_id": test_dest_id,
                        "days": 1,
                        "budget_mode": "saving",
                        "preferences": ["good_food"]
                    })
                    .to_string(),
                ))
                .expect("build request"),
        )
        .await
        .expect("execute generate");

    let status = response.status();
    let bytes = response.into_body().collect().await.unwrap().to_bytes();
    let body: Value = serde_json::from_slice(&bytes).unwrap();

    cleanup_test_destination(&pool, test_dest_id).await;

    assert_eq!(status, StatusCode::OK, "generate response: {body}");
    let items = body["days"][0]["items"].as_array().unwrap();
    assert!(!items.is_empty());
    let eat_item = items
        .iter()
        .find(|i| i["place_type"] == "eating")
        .expect("eating item from ingested data");
    assert_eq!(
        eat_item["review_summary"]["verification_status"],
        "verified"
    );
    assert_eq!(
        eat_item["review_summary"]["sources"][0]["source_url"],
        "https://www.youtube.com/watch?v=ha_eat_1"
    );

    let cafe_item = items
        .iter()
        .find(|i| i["place_type"] == "cafe")
        .expect("cafe item from ingested data");
    assert_eq!(
        cafe_item["review_summary"]["verification_status"],
        "unverified"
    );
}

#[tokio::test]
async fn slice_5_ingestion_worker_binary_runs_once_from_permitted_feed_and_exits() {
    let pool = setup_test_pool().await;
    let test_dest_id = "test-bin-worker-hue";
    cleanup_test_destination(&pool, test_dest_id).await;

    let temp_dir = std::env::temp_dir();
    let feed_path = temp_dir.join(format!("travelapp_t09_feed_{}.json", std::process::id()));
    let feed_json = json!([
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=hue_bunbo_1",
            "attribution": "Huế Ơi (YouTube)",
            "is_verified": true,
            "destination": "Thành phố test-bin-worker-hue",
            "province": "Thừa Thiên Huế",
            "place_name": "Bún Bò Huế Bà Tuyết",
            "place_type_hint": "eating",
            "est_cost": 45000,
            "lat": 16.4671,
            "lng": 107.5934,
            "tags": ["good_food"],
            "raw_text": "Nước dùng đậm đà giá 45.000 VND. Đi sáng sớm rất ngon."
        }
    ])
    .to_string();
    std::fs::write(&feed_path, feed_json).expect("write temp feed");

    let worker_bin = env!("CARGO_BIN_EXE_ingestion_worker");
    let database_url =
        std::env::var("DATABASE_URL").unwrap_or_else(|_| backend::DEFAULT_DATABASE_URL.to_string());

    let output = std::process::Command::new(worker_bin)
        .env("DATABASE_URL", &database_url)
        .arg("--once")
        .arg("--feed")
        .arg(&feed_path)
        .output()
        .expect("run ingestion_worker --once");

    let _ = std::fs::remove_file(&feed_path);

    assert!(
        output.status.success(),
        "worker failed: stdout={}, stderr={}",
        String::from_utf8_lossy(&output.stdout),
        String::from_utf8_lossy(&output.stderr)
    );

    let place_count: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM places WHERE destination_id = $1")
            .bind(test_dest_id)
            .fetch_one(&pool)
            .await
            .unwrap();

    cleanup_test_destination(&pool, test_dest_id).await;

    assert_eq!(place_count, 1);
}

#[tokio::test]
async fn slice_6_curated_feed_defaults_unverified_and_skips_empty_reviews_without_orphans() {
    let pool = setup_test_pool().await;
    let test_dest_id = "test-ing-honest-default";
    cleanup_test_destination(&pool, test_dest_id).await;

    // 1) Omitting `is_verified` in curated JSON must default to false (unverified).
    // 2) A record whose `raw_text` cleans to empty ("#dalat #onlytags") must not leave a chunkless `reviews` row.
    let feed_json = json!([
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=default_unverified_1",
            "attribution": "Unverified Default Channel",
            "destination": "test-ing-honest-default",
            "province": "Lâm Đồng",
            "place_id_hint": "honest-place-with-text",
            "place_name": "Quán Có Review",
            "place_type_hint": "eating",
            "est_cost": 40000,
            "lat": 11.9401,
            "lng": 108.4381,
            "raw_text": "Bánh ướt nóng giá 40.000 VND."
        },
        {
            "source_kind": "curated_feed",
            "source_url": "https://www.youtube.com/watch?v=empty_review_1",
            "attribution": "Hashtag Only Channel",
            "is_verified": true,
            "destination": "test-ing-honest-default",
            "province": "Lâm Đồng",
            "place_id_hint": "honest-place-empty-text",
            "place_name": "Công Viên Không Review",
            "place_type_hint": "sightseeing",
            "est_cost": 0,
            "lat": 11.9450,
            "lng": 108.4420,
            "raw_text": "   #dalat #checkin   "
        }
    ])
    .to_string();

    let connector = CuratedPermittedFeedConnector::from_json_str("honest-feed", &feed_json)
        .expect("parse curated feed");
    let records = connector.fetch_records().await.expect("fetch records");
    assert!(
        !records[0].is_verified,
        "omitted is_verified must default to false"
    );
    assert!(records[1].is_verified);

    let report = ingest_from_connector(&pool, &connector)
        .await
        .expect("ingest records");
    assert_eq!(report.places_inserted, 2);
    assert_eq!(report.reviews_upserted, 1);
    assert_eq!(report.chunks_inserted, 1);

    let default_review_verified: bool = sqlx::query_scalar(
        "SELECT is_verified FROM reviews WHERE place_id = 'honest-place-with-text'",
    )
    .fetch_one(&pool)
    .await
    .expect("fetch default review");
    assert!(!default_review_verified);

    let empty_review_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM reviews WHERE place_id = 'honest-place-empty-text'",
    )
    .fetch_one(&pool)
    .await
    .expect("count reviews for empty text place");

    cleanup_test_destination(&pool, test_dest_id).await;

    assert_eq!(
        empty_review_count, 0,
        "empty cleaned_text must never create a chunkless reviews row"
    );
}
