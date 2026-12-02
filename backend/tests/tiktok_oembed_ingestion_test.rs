use std::collections::HashMap;

use axum::body::Body;
use axum::extract::Query;
use axum::http::{Request, StatusCode};
use axum::response::IntoResponse;
use axum::routing::get;
use axum::{Json, Router};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tower::ServiceExt;

const DEST_ID: &str = "test-tiktok-oembed";
const PLACE_ID: &str = "test-tiktok-oembed-quan";
const GOOD_URL: &str = "https://www.tiktok.com/@an_vat_cao_nguyen/video/7301234567890123456";

async fn fake_oembed(Query(params): Query<HashMap<String, String>>) -> axum::response::Response {
    let url = params.get("url").cloned().unwrap_or_default();
    if url.contains("7309999999999999999") {
        return (StatusCode::NOT_FOUND, Json(json!({ "code": 404 }))).into_response();
    }
    if url.contains("7305555555555555555") {
        // What live TikTok oEmbed returns today: only embed code + id.
        return Json(json!({
            "html": "<blockquote class=\"tiktok-embed\"></blockquote>",
            "embed_product_id": "7305555555555555555"
        }))
        .into_response();
    }
    Json(json!({
        "version": "1.0",
        "type": "video",
        "title": "Bánh căn nóng giòn ở chợ đêm #dalat",
        "author_url": "https://www.tiktok.com/@an_vat_cao_nguyen",
        "author_name": "Ăn Vặt Cao Nguyên",
        "author_unique_id": "an_vat_cao_nguyen",
        "thumbnail_url": "https://p16-sign.tiktokcdn.com/thumb.jpeg",
        "provider_name": "TikTok",
        "embed_product_id": "7301234567890123456",
        "embed_type": "video"
    }))
    .into_response()
}

fn run_worker(feed_path: &std::path::Path, oembed_url: &str) -> std::process::Output {
    let database_url =
        std::env::var("DATABASE_URL").unwrap_or_else(|_| backend::DEFAULT_DATABASE_URL.to_string());
    std::process::Command::new(env!("CARGO_BIN_EXE_ingestion_worker"))
        .env("DATABASE_URL", database_url)
        .env("TIKTOK_OEMBED_URL", oembed_url)
        .arg("--once")
        .arg("--tiktok-feed")
        .arg(feed_path)
        .output()
        .expect("run ingestion_worker")
}

#[tokio::test(flavor = "multi_thread")]
async fn curated_tiktok_feed_resolves_oembed_into_review_feed_items() {
    let pool = backend::connect_and_migrate(5).await.expect("connect db");
    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(DEST_ID)
        .execute(&pool)
        .await
        .unwrap();
    sqlx::query(
        "INSERT INTO destinations (destination_id, name, province, center) \
         VALUES ($1, 'Test TikTok', 'Lâm Đồng', ST_SetSRID(ST_MakePoint(108.43, 11.94), 4326)::geography)",
    )
    .bind(DEST_ID)
    .execute(&pool)
    .await
    .unwrap();
    sqlx::query(
        "INSERT INTO places (place_id, destination_id, name, place_type, budget_tier, est_cost, \
         avg_duration_mins, coords) VALUES ($1, $2, 'Quán Bánh Căn', 'eating', 'saving', 40000, 45, \
         ST_SetSRID(ST_MakePoint(108.43, 11.94), 4326)::geography)",
    )
    .bind(PLACE_ID)
    .bind(DEST_ID)
    .execute(&pool)
    .await
    .unwrap();

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        axum::serve(listener, Router::new().route("/oembed", get(fake_oembed)))
            .await
            .unwrap();
    });
    let oembed_url = format!("http://{addr}/oembed");

    let feed_path =
        std::env::temp_dir().join(format!("travelapp_tiktok_feed_{}.json", std::process::id()));
    let feed = json!([
        {
            "place_id": PLACE_ID,
            "url": format!("{GOOD_URL}?is_from_webapp=1"),
            "curator_note": "Bánh căn trứng cút khoảng 40.000 VND, đi trước 19h."
        },
        { "place_id": PLACE_ID, "url": "https://www.tiktok.com/@quan_nho/video/7305555555555555555" },
        { "place_id": PLACE_ID, "url": "https://www.youtube.com/watch?v=abc" },
        { "place_id": PLACE_ID, "url": "https://www.tiktok.com/@someone/photo/123" },
        { "place_id": PLACE_ID, "url": "https://www.tiktok.com/@gone/video/7309999999999999999" }
    ]);
    std::fs::write(&feed_path, feed.to_string()).unwrap();

    let first = tokio::task::spawn_blocking({
        let (p, u) = (feed_path.clone(), oembed_url.clone());
        move || run_worker(&p, &u)
    })
    .await
    .unwrap();
    let first_out = String::from_utf8_lossy(&first.stdout).to_string();
    assert!(
        first.status.success(),
        "worker failed: {first_out} {}",
        String::from_utf8_lossy(&first.stderr)
    );
    assert!(
        first_out.contains("reviews_upserted=2 reviews_unchanged=0 skipped=3"),
        "{first_out}"
    );
    assert!(first_out.contains("skipped url=https://www.youtube.com/watch?v=abc"));
    assert!(
        first_out.contains("skipped url=https://www.tiktok.com/@gone/video/7309999999999999999")
    );

    let second = tokio::task::spawn_blocking({
        let (p, u) = (feed_path.clone(), oembed_url.clone());
        move || run_worker(&p, &u)
    })
    .await
    .unwrap();
    let _ = std::fs::remove_file(&feed_path);
    let second_out = String::from_utf8_lossy(&second.stdout).to_string();
    assert!(
        second_out.contains("reviews_upserted=0 reviews_unchanged=2 skipped=3"),
        "re-run must change nothing: {second_out}"
    );

    let response = backend::build_router(pool.clone())
        .oneshot(
            Request::builder()
                .uri(format!("/api/places/{PLACE_ID}/reviews"))
                .body(Body::empty())
                .unwrap(),
        )
        .await
        .unwrap();
    let status = response.status();
    let bytes = response.into_body().collect().await.unwrap().to_bytes();
    let body: Value = serde_json::from_slice(&bytes).unwrap();

    sqlx::query("DELETE FROM destinations WHERE destination_id = $1")
        .bind(DEST_ID)
        .execute(&pool)
        .await
        .unwrap();

    assert_eq!(status, StatusCode::OK, "{body}");
    assert_eq!(body["total_count"], 2, "{body}");
    let items = body["items"].as_array().unwrap();
    let by_embed = |id: &str| items.iter().find(|i| i["embed_id"] == id).expect(id);
    let item = by_embed("7301234567890123456");
    assert_eq!(item["source_url"], GOOD_URL);
    assert_eq!(item["attribution"], "@an_vat_cao_nguyen (TikTok)");
    assert_eq!(item["embed_id"], "7301234567890123456");
    assert_eq!(
        item["thumbnail_url"],
        "https://p16-sign.tiktokcdn.com/thumb.jpeg"
    );
    assert_eq!(item["caption"], "Bánh căn nóng giòn ở chợ đêm #dalat");
    assert_eq!(
        item["curator_note"],
        "Bánh căn trứng cút khoảng 40.000 VND, đi trước 19h."
    );
    assert_eq!(item["is_sample"], false);
    // oEmbed 200 does not prove the video exists, so curated rows stay unverified.
    assert_eq!(item["verification_status"], "unverified");

    // Live oEmbed shape (html + embed_product_id only): handle comes from the URL, no caption/thumbnail.
    let minimal = by_embed("7305555555555555555");
    assert_eq!(minimal["attribution"], "@quan_nho (TikTok)");
    assert!(minimal.get("caption").is_none(), "{minimal}");
    assert!(minimal.get("thumbnail_url").is_none(), "{minimal}");
    assert!(minimal.get("curator_note").is_none(), "{minimal}");
    assert_eq!(minimal["is_sample"], false);
}
