use axum::Json;
use axum::extract::{Path, Query, State};
use serde::{Deserialize, Serialize};
use sqlx::{PgPool, Row};

use crate::ApiError;
use crate::domain::{BudgetTier, PlaceType, ReviewVerificationStatus, resolve_price_range};

const DEFAULT_PAGE_LIMIT: usize = 20;
const MAX_PAGE_LIMIT: usize = 50;

#[derive(Debug, Deserialize)]
pub struct DestinationsQuery {
    pub offset: Option<usize>,
    pub limit: Option<usize>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct DestinationSummary {
    pub destination_id: String,
    pub name: String,
    pub province: String,
    pub place_count: i64,
    pub verified_review_count: i64,
    pub unverified_review_count: i64,
    /// Most days an `Itinerary` here can fill without repeating a `Place`.
    pub max_days: u8,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct DestinationsPage {
    pub offset: usize,
    pub limit: usize,
    pub total_count: i64,
    pub has_more: bool,
    pub items: Vec<DestinationSummary>,
}

#[derive(Debug, Deserialize)]
pub struct DestinationPlacesQuery {
    pub offset: Option<usize>,
    pub limit: Option<usize>,
    pub place_type: Option<PlaceType>,
    pub budget_tier: Option<BudgetTier>,
}

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct PlaceSummary {
    pub place_id: String,
    pub name: String,
    pub place_type: PlaceType,
    pub budget_tier: BudgetTier,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub est_cost: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub price_min: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub price_max: Option<i64>,
    pub avg_duration_mins: i32,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub duration_is_estimate: bool,
    pub lat: f64,
    pub lng: f64,
    pub verified_review_count: i64,
    pub unverified_review_count: i64,
    pub verification_status: ReviewVerificationStatus,
    pub is_sample: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct PlacesPage {
    pub destination_id: String,
    pub offset: usize,
    pub limit: usize,
    pub total_count: i64,
    pub has_more: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_quality_note: Option<String>,
    pub items: Vec<PlaceSummary>,
}

fn build_destination_quality_note(
    total_places: i64,
    places_with_reviews: i64,
    verified_reviews: i64,
    unverified_reviews: i64,
) -> Option<String> {
    if total_places == 0 {
        return Some("Chưa có dữ liệu Place được lập chỉ mục cho Destination này.".to_string());
    }
    if verified_reviews == 0 && unverified_reviews == 0 {
        return Some(
            "Lưu ý chất lượng nguồn: Chưa có Review cho các địa điểm ở điểm đến này; các nhận xét chưa có nguồn đều được bỏ qua.".to_string(),
        );
    }
    if verified_reviews == 0 {
        return Some(
            "Lưu ý chất lượng nguồn: Review hiện tại là nguồn tham khảo chưa kiểm chứng và độ phủ còn hạn chế; hãy đối chiếu thực tế trước khi đi.".to_string(),
        );
    }
    if places_with_reviews < total_places {
        return Some(
            "Lưu ý chất lượng nguồn: Một số địa điểm ở điểm đến này chưa có Review từ nguồn; các phần chưa rõ được bỏ qua.".to_string(),
        );
    }
    None
}

pub(crate) async fn list_destinations(
    State(pool): State<PgPool>,
    Query(query): Query<DestinationsQuery>,
) -> Result<Json<DestinationsPage>, ApiError> {
    let offset = query.offset.unwrap_or(0);
    let limit = query
        .limit
        .unwrap_or(DEFAULT_PAGE_LIMIT)
        .clamp(1, MAX_PAGE_LIMIT);

    let total_count: i64 = sqlx::query_scalar("SELECT COUNT(*)::BIGINT FROM destinations")
        .fetch_one(&pool)
        .await
        .map_err(|err| ApiError::Internal(err.to_string()))?;

    let rows = sqlx::query(
        "SELECT d.destination_id, d.name, d.province, \
         COUNT(DISTINCT p.place_id)::BIGINT AS place_count, \
         COUNT(DISTINCT r.review_id) FILTER (WHERE r.is_verified = TRUE)::BIGINT AS verified_review_count, \
         COUNT(DISTINCT r.review_id) FILTER (WHERE r.is_verified = FALSE)::BIGINT AS unverified_review_count \
         FROM destinations d \
         LEFT JOIN places p ON p.destination_id = d.destination_id \
         LEFT JOIN reviews r ON r.place_id = p.place_id \
         GROUP BY d.destination_id, d.name, d.province \
         ORDER BY d.destination_id ASC \
         LIMIT $1 OFFSET $2",
    )
    .bind(limit as i64)
    .bind(offset as i64)
    .fetch_all(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let mut items = Vec::with_capacity(rows.len());
    for row in rows {
        let destination_id: String = row.get("destination_id");
        let max_days = crate::destination_max_days(&pool, &destination_id).await?;
        items.push(DestinationSummary {
            destination_id,
            name: row.get("name"),
            province: row.get("province"),
            place_count: row.get("place_count"),
            verified_review_count: row.get("verified_review_count"),
            unverified_review_count: row.get("unverified_review_count"),
            max_days,
        });
    }

    let has_more = (offset as i64) + (items.len() as i64) < total_count;

    Ok(Json(DestinationsPage {
        offset,
        limit,
        total_count,
        has_more,
        items,
    }))
}

pub(crate) async fn list_destination_places(
    State(pool): State<PgPool>,
    Path(destination_id): Path<String>,
    Query(query): Query<DestinationPlacesQuery>,
) -> Result<Json<PlacesPage>, ApiError> {
    let destination_id = destination_id.trim().to_string();
    if destination_id.is_empty() {
        return Err(ApiError::BadRequest(
            "destination_id must not be empty".to_string(),
        ));
    }

    let place_type_filter = query.place_type.map(PlaceType::as_wire);
    let budget_tier_filter = query.budget_tier.map(BudgetTier::as_wire);

    let dest_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM destinations WHERE destination_id = $1)")
            .bind(&destination_id)
            .fetch_one(&pool)
            .await
            .map_err(|err| ApiError::Internal(err.to_string()))?;

    if !dest_exists {
        return Err(ApiError::NotFound(format!(
            "Destination '{destination_id}' was not found"
        )));
    }

    let offset = query.offset.unwrap_or(0);
    let limit = query
        .limit
        .unwrap_or(DEFAULT_PAGE_LIMIT)
        .clamp(1, MAX_PAGE_LIMIT);

    let total_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*)::BIGINT \
         FROM places \
         WHERE destination_id = $1 \
           AND ($2::text IS NULL OR place_type = $2) \
           AND ($3::text IS NULL OR budget_tier = $3)",
    )
    .bind(&destination_id)
    .bind(place_type_filter)
    .bind(budget_tier_filter)
    .fetch_one(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let stats_row = sqlx::query(
        "SELECT \
         COUNT(DISTINCT p.place_id)::BIGINT AS total_places, \
         COUNT(DISTINCT r.place_id)::BIGINT AS places_with_reviews, \
         COUNT(DISTINCT r.review_id) FILTER (WHERE r.is_verified = TRUE)::BIGINT AS verified_reviews, \
         COUNT(DISTINCT r.review_id) FILTER (WHERE r.is_verified = FALSE)::BIGINT AS unverified_reviews \
         FROM places p \
         LEFT JOIN reviews r ON r.place_id = p.place_id \
         WHERE p.destination_id = $1 \
           AND ($2::text IS NULL OR p.place_type = $2) \
           AND ($3::text IS NULL OR p.budget_tier = $3)",
    )
    .bind(&destination_id)
    .bind(place_type_filter)
    .bind(budget_tier_filter)
    .fetch_one(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let source_quality_note = build_destination_quality_note(
        stats_row.get("total_places"),
        stats_row.get("places_with_reviews"),
        stats_row.get("verified_reviews"),
        stats_row.get("unverified_reviews"),
    );

    let rows = sqlx::query(
        "SELECT p.place_id, p.name, p.place_type, p.budget_tier, p.est_cost, \
         p.price_min, p.price_max, p.avg_duration_mins, p.duration_is_estimate, p.is_sample, \
         ST_Y(p.coords::geometry) AS lat, ST_X(p.coords::geometry) AS lng, \
         COUNT(r.review_id) FILTER (WHERE r.is_verified = TRUE)::BIGINT AS verified_review_count, \
         COUNT(r.review_id) FILTER (WHERE r.is_verified = FALSE)::BIGINT AS unverified_review_count \
         FROM places p \
         LEFT JOIN reviews r ON r.place_id = p.place_id \
         WHERE p.destination_id = $1 \
           AND ($2::text IS NULL OR p.place_type = $2) \
           AND ($3::text IS NULL OR p.budget_tier = $3) \
         GROUP BY p.place_id, p.name, p.place_type, p.budget_tier, p.est_cost, \
                  p.price_min, p.price_max, p.avg_duration_mins, p.duration_is_estimate, p.coords, p.is_sample \
         ORDER BY p.place_id ASC \
         LIMIT $4 OFFSET $5",
    )
    .bind(&destination_id)
    .bind(place_type_filter)
    .bind(budget_tier_filter)
    .bind(limit as i64)
    .bind(offset as i64)
    .fetch_all(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let mut items = Vec::with_capacity(rows.len());
    for row in rows {
        let place_type_raw: String = row.get("place_type");
        let budget_tier_raw: String = row.get("budget_tier");
        let place_type = PlaceType::parse(&place_type_raw).ok_or_else(|| {
            ApiError::Internal(format!("Invalid place_type in DB: {place_type_raw}"))
        })?;
        let budget_tier = BudgetTier::parse(&budget_tier_raw).ok_or_else(|| {
            ApiError::Internal(format!("Invalid budget_tier in DB: {budget_tier_raw}"))
        })?;
        let est_cost: Option<i64> = row.get("est_cost");
        let raw_min: Option<i64> = row.get("price_min");
        let raw_max: Option<i64> = row.get("price_max");
        let (price_min, price_max) = resolve_price_range(raw_min, raw_max, est_cost);
        let verified_review_count: i64 = row.get("verified_review_count");
        let unverified_review_count: i64 = row.get("unverified_review_count");
        let verification_status = if verified_review_count > 0 && unverified_review_count == 0 {
            ReviewVerificationStatus::Verified
        } else {
            ReviewVerificationStatus::Unverified
        };

        items.push(PlaceSummary {
            place_id: row.get("place_id"),
            name: row.get("name"),
            place_type,
            budget_tier,
            est_cost,
            price_min,
            price_max,
            avg_duration_mins: row.get("avg_duration_mins"),
            duration_is_estimate: row.get("duration_is_estimate"),
            lat: row.get("lat"),
            lng: row.get("lng"),
            verified_review_count,
            unverified_review_count,
            verification_status,
            is_sample: row.get("is_sample"),
        });
    }

    let has_more = (offset as i64) + (items.len() as i64) < total_count;

    Ok(Json(PlacesPage {
        destination_id,
        offset,
        limit,
        total_count,
        has_more,
        source_quality_note,
        items,
    }))
}
