use std::collections::{HashMap, HashSet};

use axum::Json;
use axum::extract::{Path, Query, State};
use serde::{Deserialize, Serialize};
use sqlx::{PgPool, Row};

use crate::domain::{
    BudgetTier, PlaceType, ReviewVerificationStatus, UniqueCleanList, clean_review_text,
    normalize_whitespace,
};
use crate::{ApiError, REAL_OVER_SAMPLE_SQL};

/// OSM rows are `Place` attribution (ODbL), not videos, so the Video feed skips them.
const NOT_OSM_SQL: &str = "r.source_url NOT LIKE 'https://www.openstreetmap.org/%'";

const DEFAULT_PAGE_LIMIT: usize = 5;
const MAX_PAGE_LIMIT: usize = 20;
const MAX_HIGHLIGHTS_PER_REVIEW: usize = 3;

#[derive(Debug, Deserialize)]
pub struct ReviewsPageQuery {
    pub offset: Option<usize>,
    pub limit: Option<usize>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct ReviewFeedItem {
    pub review_id: String,
    pub source_url: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub video_stream_url: Option<String>,
    pub attribution: String,
    pub verification_status: ReviewVerificationStatus,
    pub cleaned_summary: String,
    pub highlighted_foods: Vec<String>,
    pub cost_tips: Vec<String>,
    pub experience_notes: Vec<String>,
    pub is_sample: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub embed_id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub thumbnail_url: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub caption: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub curator_note: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PlaceReviewsPage {
    pub place_id: String,
    pub total_count: i64,
    pub has_more: bool,
    pub requires_network: bool,
    pub items: Vec<ReviewFeedItem>,
}

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct DestinationReviewFeedItem {
    pub place_id: String,
    pub place_name: String,
    pub place_type: PlaceType,
    pub budget_tier: BudgetTier,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub est_cost: Option<i64>,
    pub lat: f64,
    pub lng: f64,
    #[serde(flatten)]
    pub review: ReviewFeedItem,
}

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct DestinationReviewsPage {
    pub destination_id: String,
    pub total_count: i64,
    pub has_more: bool,
    pub requires_network: bool,
    pub items: Vec<DestinationReviewFeedItem>,
}

struct ReviewRow {
    review_id: String,
    source_url: String,
    attribution: String,
    is_verified: bool,
    is_sample: bool,
    embed_id: Option<String>,
    thumbnail_url: Option<String>,
    caption: Option<String>,
    curator_note: Option<String>,
}

struct DestinationReviewRow {
    place_id: String,
    place_name: String,
    place_type: PlaceType,
    budget_tier: BudgetTier,
    est_cost: Option<i64>,
    lat: f64,
    lng: f64,
    review: ReviewRow,
}

struct ChunkRow {
    cleaned_text: String,
    highlight_food: Option<String>,
    cost_tip: Option<String>,
    experience_note: Option<String>,
    is_verified: bool,
}

fn build_feed_item(review: ReviewRow, chunks: Vec<ChunkRow>) -> ReviewFeedItem {
    let mut seen_texts = HashSet::new();
    let mut summary_parts = Vec::new();
    let mut highlighted_foods = UniqueCleanList::new(MAX_HIGHLIGHTS_PER_REVIEW);
    let mut cost_tips = UniqueCleanList::new(MAX_HIGHLIGHTS_PER_REVIEW);
    let mut experience_notes = UniqueCleanList::new(MAX_HIGHLIGHTS_PER_REVIEW);
    let all_verified =
        review.is_verified && !chunks.is_empty() && chunks.iter().all(|c| c.is_verified);

    for chunk in chunks {
        let cleaned = clean_review_text(&chunk.cleaned_text);
        if !cleaned.is_empty() && seen_texts.insert(cleaned.to_lowercase()) {
            summary_parts.push(cleaned);
        }
        highlighted_foods.push_cleaned(chunk.highlight_food.as_deref());
        cost_tips.push_cleaned(chunk.cost_tip.as_deref());
        experience_notes.push_cleaned(chunk.experience_note.as_deref());
    }

    ReviewFeedItem {
        review_id: review.review_id,
        source_url: review.source_url.trim().to_string(),
        video_stream_url: None,
        attribution: normalize_whitespace(&review.attribution),
        verification_status: if all_verified {
            ReviewVerificationStatus::Verified
        } else {
            ReviewVerificationStatus::Unverified
        },
        cleaned_summary: summary_parts.join(" "),
        highlighted_foods: highlighted_foods.items,
        cost_tips: cost_tips.items,
        experience_notes: experience_notes.items,
        is_sample: review.is_sample,
        embed_id: review.embed_id,
        thumbnail_url: review.thumbnail_url,
        caption: review.caption,
        curator_note: review.curator_note,
    }
}

fn parse_pagination(query: &ReviewsPageQuery) -> (usize, usize) {
    let offset = query.offset.unwrap_or(0);
    let limit = query
        .limit
        .unwrap_or(DEFAULT_PAGE_LIMIT)
        .clamp(1, MAX_PAGE_LIMIT);
    (offset, limit)
}

async fn fetch_chunks_by_review_ids(
    pool: &PgPool,
    review_ids: &[String],
) -> Result<HashMap<String, Vec<ChunkRow>>, ApiError> {
    let mut chunks_by_review: HashMap<String, Vec<ChunkRow>> = HashMap::new();
    if review_ids.is_empty() {
        return Ok(chunks_by_review);
    }

    let chunk_rows = sqlx::query(
        "SELECT review_id, cleaned_text, highlight_food, cost_tip, experience_note, is_verified \
         FROM review_chunks \
         WHERE review_id = ANY($1) \
         ORDER BY review_id ASC, chunk_index ASC, chunk_id ASC",
    )
    .bind(review_ids)
    .fetch_all(pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    for row in chunk_rows {
        let review_id: String = row.get("review_id");
        chunks_by_review
            .entry(review_id)
            .or_default()
            .push(ChunkRow {
                cleaned_text: row.get("cleaned_text"),
                highlight_food: row.get("highlight_food"),
                cost_tip: row.get("cost_tip"),
                experience_note: row.get("experience_note"),
                is_verified: row.get("is_verified"),
            });
    }

    Ok(chunks_by_review)
}

async fn ensure_entity_exists(
    pool: &PgPool,
    sql: &str,
    entity_id: &str,
    not_found_message: String,
) -> Result<(), ApiError> {
    let exists: bool = sqlx::query_scalar(sql)
        .bind(entity_id)
        .fetch_one(pool)
        .await
        .map_err(|err| ApiError::Internal(err.to_string()))?;

    if !exists {
        return Err(ApiError::NotFound(not_found_message));
    }
    Ok(())
}

pub(crate) async fn get_place_reviews(
    State(pool): State<PgPool>,
    Path(place_id): Path<String>,
    Query(query): Query<ReviewsPageQuery>,
) -> Result<Json<PlaceReviewsPage>, ApiError> {
    let place_id = place_id.trim().to_string();
    if place_id.is_empty() {
        return Err(ApiError::BadRequest(
            "place_id must not be empty".to_string(),
        ));
    }

    let (offset, limit) = parse_pagination(&query);

    ensure_entity_exists(
        &pool,
        "SELECT EXISTS(SELECT 1 FROM places WHERE place_id = $1)",
        &place_id,
        format!("Place '{place_id}' was not found"),
    )
    .await?;

    let total_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*)::BIGINT \
         FROM reviews r \
         WHERE r.place_id = $1 \
           AND (r.embed_id IS NOT NULL OR EXISTS (SELECT 1 FROM review_chunks rc WHERE rc.review_id = r.review_id))",
    )
    .bind(&place_id)
    .fetch_one(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let review_rows = sqlx::query(
        "SELECT r.review_id, r.source_url, r.attribution, r.is_verified, r.is_sample, r.embed_id, r.thumbnail_url, r.caption, r.curator_note \
         FROM reviews r \
         WHERE r.place_id = $1 \
           AND (r.embed_id IS NOT NULL OR EXISTS (SELECT 1 FROM review_chunks rc WHERE rc.review_id = r.review_id)) \
         ORDER BY r.is_verified DESC, r.review_id ASC \
         LIMIT $2 OFFSET $3",
    )
    .bind(&place_id)
    .bind(limit as i64)
    .bind(offset as i64)
    .fetch_all(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let reviews: Vec<ReviewRow> = review_rows
        .into_iter()
        .map(|row| ReviewRow {
            review_id: row.get("review_id"),
            source_url: row.get("source_url"),
            attribution: row.get("attribution"),
            is_verified: row.get("is_verified"),
            is_sample: row.get("is_sample"),
            embed_id: row.get("embed_id"),
            thumbnail_url: row.get("thumbnail_url"),
            caption: row.get("caption"),
            curator_note: row.get("curator_note"),
        })
        .collect();

    let review_ids: Vec<String> = reviews.iter().map(|r| r.review_id.clone()).collect();
    let mut chunks_by_review = fetch_chunks_by_review_ids(&pool, &review_ids).await?;

    let items: Vec<ReviewFeedItem> = reviews
        .into_iter()
        .map(|review| {
            let chunks = chunks_by_review
                .remove(&review.review_id)
                .unwrap_or_default();
            build_feed_item(review, chunks)
        })
        .collect();

    let has_more = (offset as i64) + (items.len() as i64) < total_count;

    Ok(Json(PlaceReviewsPage {
        place_id,
        total_count,
        has_more,
        requires_network: true,
        items,
    }))
}

pub(crate) async fn get_destination_reviews(
    State(pool): State<PgPool>,
    Path(destination_id): Path<String>,
    Query(query): Query<ReviewsPageQuery>,
) -> Result<Json<DestinationReviewsPage>, ApiError> {
    let destination_id = destination_id.trim().to_string();
    if destination_id.is_empty() {
        return Err(ApiError::BadRequest(
            "destination_id must not be empty".to_string(),
        ));
    }

    let (offset, limit) = parse_pagination(&query);

    ensure_entity_exists(
        &pool,
        "SELECT EXISTS(SELECT 1 FROM destinations WHERE destination_id = $1)",
        &destination_id,
        format!("Destination '{destination_id}' was not found"),
    )
    .await?;

    let total_count: i64 = sqlx::query_scalar(&format!(
        "SELECT COUNT(*)::BIGINT \
         FROM reviews r \
         INNER JOIN places p ON p.place_id = r.place_id \
         WHERE p.destination_id = $1 AND {NOT_OSM_SQL} AND {REAL_OVER_SAMPLE_SQL} \
           AND (r.embed_id IS NOT NULL OR EXISTS (SELECT 1 FROM review_chunks rc WHERE rc.review_id = r.review_id))"
    ))
    .bind(&destination_id)
    .fetch_one(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let rows = sqlx::query(&format!(
        "SELECT r.review_id, r.source_url, r.attribution, r.is_verified, r.is_sample, r.embed_id, r.thumbnail_url, r.caption, r.curator_note, \
                p.place_id, p.name AS place_name, p.place_type, p.budget_tier, p.est_cost, \
                ST_Y(p.coords::geometry) AS lat, ST_X(p.coords::geometry) AS lng \
         FROM reviews r \
         INNER JOIN places p ON p.place_id = r.place_id \
         WHERE p.destination_id = $1 AND {NOT_OSM_SQL} AND {REAL_OVER_SAMPLE_SQL} \
           AND (r.embed_id IS NOT NULL OR EXISTS (SELECT 1 FROM review_chunks rc WHERE rc.review_id = r.review_id)) \
         ORDER BY r.is_verified DESC, r.review_id ASC \
         LIMIT $2 OFFSET $3"
    ))
    .bind(&destination_id)
    .bind(limit as i64)
    .bind(offset as i64)
    .fetch_all(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let mut destination_rows = Vec::with_capacity(rows.len());
    let mut review_ids = Vec::with_capacity(rows.len());
    for row in rows {
        let place_type_raw: String = row.get("place_type");
        let budget_tier_raw: String = row.get("budget_tier");
        let place_type = PlaceType::parse(&place_type_raw)
            .ok_or_else(|| ApiError::Internal(format!("Invalid place_type '{place_type_raw}'")))?;
        let budget_tier = BudgetTier::parse(&budget_tier_raw).ok_or_else(|| {
            ApiError::Internal(format!("Invalid budget_tier '{budget_tier_raw}'"))
        })?;
        let review = ReviewRow {
            review_id: row.get("review_id"),
            source_url: row.get("source_url"),
            attribution: row.get("attribution"),
            is_verified: row.get("is_verified"),
            is_sample: row.get("is_sample"),
            embed_id: row.get("embed_id"),
            thumbnail_url: row.get("thumbnail_url"),
            caption: row.get("caption"),
            curator_note: row.get("curator_note"),
        };
        review_ids.push(review.review_id.clone());
        destination_rows.push(DestinationReviewRow {
            place_id: row.get("place_id"),
            place_name: row.get("place_name"),
            place_type,
            budget_tier,
            est_cost: row.get("est_cost"),
            lat: row.get("lat"),
            lng: row.get("lng"),
            review,
        });
    }

    let mut chunks_by_review = fetch_chunks_by_review_ids(&pool, &review_ids).await?;

    let items: Vec<DestinationReviewFeedItem> = destination_rows
        .into_iter()
        .map(|entry| {
            let chunks = chunks_by_review
                .remove(&entry.review.review_id)
                .unwrap_or_default();
            DestinationReviewFeedItem {
                place_id: entry.place_id,
                place_name: entry.place_name,
                place_type: entry.place_type,
                budget_tier: entry.budget_tier,
                est_cost: entry.est_cost,
                lat: entry.lat,
                lng: entry.lng,
                review: build_feed_item(entry.review, chunks),
            }
        })
        .collect();

    let has_more = (offset as i64) + (items.len() as i64) < total_count;

    Ok(Json(DestinationReviewsPage {
        destination_id,
        total_count,
        has_more,
        requires_network: true,
        items,
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn build_feed_item_with_zero_chunks_is_never_verified() {
        let item = build_feed_item(
            ReviewRow {
                review_id: "rev-empty".to_string(),
                source_url: "https://www.youtube.com/watch?v=empty".to_string(),
                attribution: "Test Channel".to_string(),
                is_verified: true,
                is_sample: false,
                embed_id: None,
                thumbnail_url: None,
                caption: None,
                curator_note: None,
            },
            Vec::new(),
        );
        assert_eq!(
            item.verification_status,
            ReviewVerificationStatus::Unverified
        );
        assert!(item.video_stream_url.is_none());
    }
}
