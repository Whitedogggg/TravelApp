pub mod domain;
pub mod ingestion;
pub mod reviews_api;

use std::collections::HashMap;

use axum::extract::State;
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Json, Router};
use serde::Serialize;
use sqlx::postgres::PgPoolOptions;
use sqlx::{PgPool, Row};

use crate::domain::{
    BudgetTier, GenerateItineraryRequest, Itinerary, PlaceRecord, PlaceType, ReviewChunkRecord,
    build_grounded_itinerary,
};

pub const DEFAULT_DATABASE_URL: &str = "postgres://postgres@127.0.0.1:5433/travelapp";
const MAX_ITINERARY_DAYS: u8 = 14;

#[derive(Debug, Serialize)]
struct ErrorBody {
    error: &'static str,
    message: String,
}

pub(crate) enum ApiError {
    BadRequest(String),
    NotFound(String),
    Internal(String),
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let (status, error, message) = match self {
            Self::BadRequest(msg) => (StatusCode::BAD_REQUEST, "invalid_request", msg),
            Self::NotFound(msg) => (StatusCode::NOT_FOUND, "not_found", msg),
            Self::Internal(msg) => (StatusCode::INTERNAL_SERVER_ERROR, "internal_error", msg),
        };
        (status, Json(ErrorBody { error, message })).into_response()
    }
}

pub async fn connect_and_migrate(max_connections: u32) -> Result<PgPool, sqlx::Error> {
    let database_url =
        std::env::var("DATABASE_URL").unwrap_or_else(|_| DEFAULT_DATABASE_URL.to_string());
    let pool = PgPoolOptions::new()
        .max_connections(max_connections)
        .connect(&database_url)
        .await?;
    sqlx::migrate!("./migrations").run(&pool).await?;
    Ok(pool)
}

pub fn build_router(pool: PgPool) -> Router {
    Router::new()
        .route("/health", get(health))
        .route("/api/itineraries/generate", post(generate_itinerary))
        .route(
            "/api/places/{place_id}/reviews",
            get(reviews_api::get_place_reviews),
        )
        .with_state(pool)
}

async fn health() -> Json<serde_json::Value> {
    Json(serde_json::json!({ "status": "ok" }))
}

async fn fetch_destination_places(
    pool: &PgPool,
    destination_id: &str,
) -> Result<(String, Vec<PlaceRecord>), ApiError> {
    let destination_name: Option<String> =
        sqlx::query_scalar("SELECT name FROM destinations WHERE destination_id = $1")
            .bind(destination_id)
            .fetch_optional(pool)
            .await
            .map_err(|err| ApiError::Internal(err.to_string()))?;

    let destination_name = destination_name.ok_or_else(|| {
        ApiError::NotFound(format!("Destination '{destination_id}' was not found"))
    })?;

    let rows = sqlx::query(
        "SELECT place_id, name, place_type, budget_tier, est_cost, price_min, price_max, \
         avg_duration_mins, ST_Y(coords::geometry) AS lat, ST_X(coords::geometry) AS lng, tags \
         FROM places WHERE destination_id = $1 ORDER BY place_id ASC",
    )
    .bind(destination_id)
    .fetch_all(pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let review_rows = sqlx::query(
        "SELECT rc.place_id, rc.cleaned_text, rc.highlight_food, rc.cost_tip, \
         rc.experience_note, r.source_url, r.attribution, \
         (r.is_verified AND rc.is_verified) AS is_verified \
         FROM review_chunks rc \
         JOIN reviews r ON r.review_id = rc.review_id \
         JOIN places p ON p.place_id = rc.place_id \
         WHERE p.destination_id = $1 \
         ORDER BY rc.place_id ASC, rc.chunk_index ASC, rc.chunk_id ASC",
    )
    .bind(destination_id)
    .fetch_all(pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let mut chunks_by_place: HashMap<String, Vec<ReviewChunkRecord>> = HashMap::new();
    for row in review_rows {
        let place_id: String = row.get("place_id");
        chunks_by_place
            .entry(place_id)
            .or_default()
            .push(ReviewChunkRecord {
                cleaned_text: row.get("cleaned_text"),
                highlight_food: row.get("highlight_food"),
                cost_tip: row.get("cost_tip"),
                experience_note: row.get("experience_note"),
                source_url: row.get("source_url"),
                attribution: row.get("attribution"),
                is_verified: row.get("is_verified"),
            });
    }

    let mut places = Vec::with_capacity(rows.len());
    for row in rows {
        let place_type_raw: String = row.get("place_type");
        let budget_tier_raw: String = row.get("budget_tier");
        let est_cost: i64 = row.get("est_cost");
        let raw_price_min: i64 = row.get("price_min");
        let raw_price_max: i64 = row.get("price_max");
        let (price_min, price_max) = if raw_price_max == 0 && est_cost > 0 {
            (est_cost, est_cost)
        } else {
            (raw_price_min, raw_price_max)
        };

        let place_type = PlaceType::parse(&place_type_raw).ok_or_else(|| {
            ApiError::Internal(format!("Invalid place_type in DB: {place_type_raw}"))
        })?;
        let budget_tier = BudgetTier::parse(&budget_tier_raw).ok_or_else(|| {
            ApiError::Internal(format!("Invalid budget_tier in DB: {budget_tier_raw}"))
        })?;

        let place_id: String = row.get("place_id");
        let review_chunks = chunks_by_place.remove(&place_id).unwrap_or_default();

        places.push(PlaceRecord {
            place_id,
            name: row.get("name"),
            place_type,
            budget_tier,
            est_cost,
            price_min,
            price_max,
            avg_duration_mins: row.get("avg_duration_mins"),
            lat: row.get("lat"),
            lng: row.get("lng"),
            tags: row.get("tags"),
            review_chunks,
        });
    }

    Ok((destination_name, places))
}

async fn generate_itinerary(
    State(pool): State<PgPool>,
    Json(payload): Json<GenerateItineraryRequest>,
) -> Result<Json<Itinerary>, ApiError> {
    let destination_id = payload.destination_id.trim().to_string();
    if destination_id.is_empty() {
        return Err(ApiError::BadRequest(
            "destination_id must not be empty".to_string(),
        ));
    }
    if payload.days == 0 || payload.days > MAX_ITINERARY_DAYS {
        return Err(ApiError::BadRequest(format!(
            "days must be between 1 and {MAX_ITINERARY_DAYS}"
        )));
    }

    let (destination_name, places) = fetch_destination_places(&pool, &destination_id).await?;
    let itinerary =
        build_grounded_itinerary(&payload, destination_name, &places).ok_or_else(|| {
            ApiError::NotFound(format!(
                "No pre-indexed Places available for Destination '{destination_id}'"
            ))
        })?;

    Ok(Json(itinerary))
}
