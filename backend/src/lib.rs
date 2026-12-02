pub mod cache;
pub mod destinations_api;
pub mod domain;
pub mod ingestion;
pub mod llm;
pub mod reviews_api;

use std::collections::HashMap;
use std::sync::Arc;

use axum::extract::{FromRef, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Json, Router};
use serde::Serialize;
use sqlx::postgres::PgPoolOptions;
use sqlx::{PgPool, Row};

use crate::cache::{ItineraryTemplateCache, NormalizedTemplateKey};
use crate::domain::{
    BudgetMode, BudgetTier, GenerateItineraryRequest, Itinerary, PlaceRecord, PlaceType,
    ReviewChunkRecord, max_itinerary_days, resolve_price_range,
};
use crate::llm::{LlmPlannerClient, generate_grounded_itinerary_with_llm, llm_client_from_env};

#[derive(Clone)]
struct AppState {
    pool: PgPool,
    llm: Arc<dyn LlmPlannerClient>,
    cache: Option<Arc<ItineraryTemplateCache>>,
}

impl FromRef<AppState> for PgPool {
    fn from_ref(state: &AppState) -> Self {
        state.pool.clone()
    }
}

pub const DEFAULT_DATABASE_URL: &str = "postgres://postgres@127.0.0.1:5433/travelapp";
const MAX_ITINERARY_DAYS: u8 = 14;
const MAX_TRAVELERS: u8 = 20;
const MAX_RADIUS_KM: f64 = 500.0;

struct PlaceQueryFilter<'a> {
    destination_id: &'a str,
    radius_meters: Option<f64>,
    center_lat: Option<f64>,
    center_lng: Option<f64>,
    place_types: Vec<String>,
    budget_tiers: Vec<String>,
}

fn validate_spatial_filter(payload: &GenerateItineraryRequest) -> Result<Option<f64>, ApiError> {
    match (payload.center_lat, payload.center_lng) {
        (Some(lat), Some(lng)) => {
            if !lat.is_finite() || !(-90.0..=90.0).contains(&lat) {
                return Err(ApiError::BadRequest(
                    "center_lat must be between -90 and 90".to_string(),
                ));
            }
            if !lng.is_finite() || !(-180.0..=180.0).contains(&lng) {
                return Err(ApiError::BadRequest(
                    "center_lng must be between -180 and 180".to_string(),
                ));
            }
        }
        (None, None) => {}
        _ => {
            return Err(ApiError::BadRequest(
                "center_lat and center_lng must both be provided together".to_string(),
            ));
        }
    }

    match payload.radius_km {
        Some(radius) if !radius.is_finite() || radius <= 0.0 || radius > MAX_RADIUS_KM => {
            Err(ApiError::BadRequest(format!(
                "radius_km must be greater than 0 and at most {MAX_RADIUS_KM}"
            )))
        }
        Some(radius) => Ok(Some(radius * 1000.0)),
        None => Ok(None),
    }
}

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
    build_router_with_llm(pool, llm_client_from_env())
}

pub fn build_router_with_llm(pool: PgPool, llm: Arc<dyn LlmPlannerClient>) -> Router {
    let cache = std::env::var("ENABLE_ITINERARY_TEMPLATE_CACHE")
        .is_ok_and(|val| val.trim().eq_ignore_ascii_case("true"))
        .then(|| Arc::new(ItineraryTemplateCache::default()));
    build_router_with_optional_cache(pool, llm, cache)
}

pub fn build_router_with_llm_and_cache(
    pool: PgPool,
    llm: Arc<dyn LlmPlannerClient>,
    cache: Arc<ItineraryTemplateCache>,
) -> Router {
    build_router_with_optional_cache(pool, llm, Some(cache))
}

fn build_router_with_optional_cache(
    pool: PgPool,
    llm: Arc<dyn LlmPlannerClient>,
    cache: Option<Arc<ItineraryTemplateCache>>,
) -> Router {
    Router::new()
        .route("/health", get(health))
        .route(
            "/api/destinations",
            get(destinations_api::list_destinations),
        )
        .route(
            "/api/destinations/{destination_id}/places",
            get(destinations_api::list_destination_places),
        )
        .route(
            "/api/destinations/{destination_id}/reviews",
            get(reviews_api::get_destination_reviews),
        )
        .route("/api/itineraries/generate", post(generate_itinerary))
        .route(
            "/api/places/{place_id}/reviews",
            get(reviews_api::get_place_reviews),
        )
        .with_state(AppState { pool, llm, cache })
}

async fn health() -> Json<serde_json::Value> {
    Json(serde_json::json!({ "status": "ok" }))
}

/// SQL predicate on alias `p`: sample (dev) Places drop out once their `Destination` has real ones.
pub(crate) const REAL_OVER_SAMPLE_SQL: &str = "(NOT p.is_sample OR NOT EXISTS (SELECT 1 FROM places rp \
     WHERE rp.destination_id = p.destination_id AND NOT rp.is_sample))";

async fn fetch_destination_places(
    pool: &PgPool,
    filter: &PlaceQueryFilter<'_>,
) -> Result<(String, Vec<PlaceRecord>), ApiError> {
    let destination_name: Option<String> =
        sqlx::query_scalar("SELECT name FROM destinations WHERE destination_id = $1")
            .bind(filter.destination_id)
            .fetch_optional(pool)
            .await
            .map_err(|err| ApiError::Internal(err.to_string()))?;

    let destination_name = destination_name.ok_or_else(|| {
        ApiError::NotFound(format!(
            "Destination '{}' was not found",
            filter.destination_id
        ))
    })?;

    let rows = sqlx::query(&format!(
        "SELECT p.place_id, p.name, p.place_type, p.budget_tier, p.est_cost, p.price_min, \
         p.price_max, p.avg_duration_mins, ST_Y(p.coords::geometry) AS lat, \
         ST_X(p.coords::geometry) AS lng, p.is_sample, \
         ST_ClusterDBSCAN(p.coords::geometry, eps := 0.018, minpoints := 1) OVER () AS cluster_id, \
         p.tags \
         FROM places p \
         JOIN destinations d ON d.destination_id = p.destination_id \
         WHERE p.destination_id = $1 AND {REAL_OVER_SAMPLE_SQL} \
           AND ( \
             $2::double precision IS NULL \
             OR ST_DWithin( \
                 p.coords, \
                 CASE \
                     WHEN $3::double precision IS NOT NULL AND $4::double precision IS NOT NULL \
                     THEN ST_SetSRID(ST_MakePoint($4, $3), 4326)::geography \
                     ELSE d.center \
                 END, \
                 $2 \
             ) \
           ) \
           AND (CARDINALITY($5::text[]) = 0 OR p.place_type = ANY($5::text[])) \
           AND (CARDINALITY($6::text[]) = 0 OR p.budget_tier = ANY($6::text[])) \
         ORDER BY ST_Distance( \
             p.coords, \
             CASE \
                 WHEN $3::double precision IS NOT NULL AND $4::double precision IS NOT NULL \
                 THEN ST_SetSRID(ST_MakePoint($4, $3), 4326)::geography \
                 ELSE d.center \
             END \
         ) ASC, p.place_id ASC"
    ))
    .bind(filter.destination_id)
    .bind(filter.radius_meters)
    .bind(filter.center_lat)
    .bind(filter.center_lng)
    .bind(&filter.place_types)
    .bind(&filter.budget_tiers)
    .fetch_all(pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let place_ids: Vec<String> = rows.iter().map(|row| row.get("place_id")).collect();
    let review_rows = if place_ids.is_empty() {
        Vec::new()
    } else {
        sqlx::query(
            "SELECT rc.place_id, rc.cleaned_text, rc.highlight_food, rc.cost_tip, \
             rc.experience_note, r.source_url, r.attribution, \
             (r.is_verified AND rc.is_verified) AS is_verified \
             FROM review_chunks rc \
             JOIN reviews r ON r.review_id = rc.review_id \
             WHERE rc.place_id = ANY($1) \
             ORDER BY rc.place_id ASC, rc.chunk_index ASC, rc.chunk_id ASC",
        )
        .bind(&place_ids)
        .fetch_all(pool)
        .await
        .map_err(|err| ApiError::Internal(err.to_string()))?
    };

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
        let est_cost: Option<i64> = row.get("est_cost");
        let raw_price_min: Option<i64> = row.get("price_min");
        let raw_price_max: Option<i64> = row.get("price_max");
        let (price_min, price_max) = resolve_price_range(raw_price_min, raw_price_max, est_cost);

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
            cluster_id: row.get("cluster_id"),
            tags: row.get("tags"),
            is_sample: row.get("is_sample"),
            review_chunks,
        });
    }

    Ok((destination_name, places))
}

/// Max days a `Destination` supports for every `BudgetMode`, after the lodging hard filter.
pub(crate) async fn destination_max_days(
    pool: &PgPool,
    destination_id: &str,
) -> Result<u8, ApiError> {
    let filter = PlaceQueryFilter {
        destination_id,
        radius_meters: None,
        center_lat: None,
        center_lng: None,
        place_types: Vec::new(),
        budget_tiers: Vec::new(),
    };
    let (_, places) = fetch_destination_places(pool, &filter).await?;
    let max_for = |budget_mode: BudgetMode| {
        let allowed: Vec<PlaceRecord> = places
            .iter()
            .filter(|p| {
                p.place_type != PlaceType::Lodging || budget_mode.allows_lodging_tier(p.budget_tier)
            })
            .cloned()
            .collect();
        let request = GenerateItineraryRequest {
            destination_id: destination_id.to_string(),
            days: 1,
            travelers: domain::DEFAULT_TRAVELERS,
            budget_mode,
            preferences: Vec::new(),
            radius_km: None,
            center_lat: None,
            center_lng: None,
            place_types: Vec::new(),
            budget_tiers: Vec::new(),
        };
        let max = max_itinerary_days(&request, &allowed, MAX_ITINERARY_DAYS);
        // Multi-day trips need allowed-tier lodging (see generate_itinerary).
        let has_lodging =
            |list: &[PlaceRecord]| list.iter().any(|p| p.place_type == PlaceType::Lodging);
        if has_lodging(&allowed) || !has_lodging(&places) {
            max
        } else {
            max.min(1)
        }
    };
    Ok(max_for(BudgetMode::Saving).min(max_for(BudgetMode::Comfort)))
}

async fn generate_itinerary(
    State(state): State<AppState>,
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
    if payload.travelers == 0 || payload.travelers > MAX_TRAVELERS {
        return Err(ApiError::BadRequest(format!(
            "travelers must be between 1 and {MAX_TRAVELERS}"
        )));
    }

    let radius_meters = validate_spatial_filter(&payload)?;
    let cache_key = NormalizedTemplateKey::from_request(&payload);
    if let Some(cached) = state.cache.as_ref().and_then(|cache| cache.get(&cache_key)) {
        return Ok(Json(cached));
    }

    let filter = PlaceQueryFilter {
        destination_id: &destination_id,
        radius_meters,
        center_lat: payload.center_lat,
        center_lng: payload.center_lng,
        place_types: payload
            .place_types
            .iter()
            .map(|pt| pt.as_wire().to_string())
            .collect(),
        budget_tiers: payload
            .budget_tiers
            .iter()
            .map(|tier| tier.as_wire().to_string())
            .collect(),
    };

    let (destination_name, mut places) = fetch_destination_places(&state.pool, &filter).await?;
    // Hard lodging filter before both the deterministic planner and the LLM candidate set, so
    // the LLM validator rejects any wrong-tier lodging as an unknown place_id and falls back.
    let had_lodging = places.iter().any(|p| p.place_type == PlaceType::Lodging);
    places.retain(|p| {
        p.place_type != PlaceType::Lodging || payload.budget_mode.allows_lodging_tier(p.budget_tier)
    });
    if had_lodging && payload.days > 1 && !places.iter().any(|p| p.place_type == PlaceType::Lodging)
    {
        return Err(ApiError::NotFound(format!(
            "No lodging matching budget_mode '{}' is available for Destination '{destination_id}' with the selected filters",
            payload.budget_mode.as_wire()
        )));
    }
    let max_days = max_itinerary_days(&payload, &places, MAX_ITINERARY_DAYS);
    if max_days > 0 && payload.days > max_days {
        return Err(ApiError::BadRequest(format!(
            "Destination '{destination_id}' supports at most {max_days} days without repeating a Place; requested {} days",
            payload.days
        )));
    }
    let (mut itinerary, cacheable) = generate_grounded_itinerary_with_llm(
        state.llm.as_ref(),
        &payload,
        destination_name,
        &places,
    )
    .await
    .ok_or_else(|| {
        ApiError::NotFound(format!(
            "No pre-indexed Places available for Destination '{destination_id}' matching the selected filters"
        ))
    })?;
    itinerary.preferences = cache_key.preferences.clone();
    if cacheable && let Some(cache) = &state.cache {
        cache.insert(cache_key, itinerary.clone());
    }

    Ok(Json(itinerary))
}
