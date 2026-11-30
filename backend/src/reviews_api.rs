use std::collections::{HashMap, HashSet};

use axum::Json;
use axum::extract::{Path, Query, State};
use serde::{Deserialize, Serialize};
use sqlx::{PgPool, Row};

use crate::ApiError;
use crate::domain::{
    ReviewVerificationStatus, UniqueCleanList, clean_review_text, normalize_whitespace,
};

const DEFAULT_PAGE_LIMIT: usize = 5;
const MAX_PAGE_LIMIT: usize = 20;
const MAX_HIGHLIGHTS_PER_REVIEW: usize = 3;

#[derive(Debug, Deserialize)]
pub struct PlaceReviewsQuery {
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
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PlaceReviewsPage {
    pub place_id: String,
    pub total_count: i64,
    pub has_more: bool,
    pub requires_network: bool,
    pub items: Vec<ReviewFeedItem>,
}

struct ReviewRow {
    review_id: String,
    source_url: String,
    attribution: String,
    is_verified: bool,
}

struct ChunkRow {
    cleaned_text: String,
    highlight_food: Option<String>,
    cost_tip: Option<String>,
    is_verified: bool,
}

fn build_feed_item(review: ReviewRow, chunks: Vec<ChunkRow>) -> ReviewFeedItem {
    let mut seen_texts = HashSet::new();
    let mut summary_parts = Vec::new();
    let mut highlighted_foods = UniqueCleanList::new(MAX_HIGHLIGHTS_PER_REVIEW);
    let mut cost_tips = UniqueCleanList::new(MAX_HIGHLIGHTS_PER_REVIEW);
    let all_verified =
        review.is_verified && !chunks.is_empty() && chunks.iter().all(|c| c.is_verified);

    for chunk in chunks {
        let cleaned = clean_review_text(&chunk.cleaned_text);
        if !cleaned.is_empty() && seen_texts.insert(cleaned.to_lowercase()) {
            summary_parts.push(cleaned);
        }
        highlighted_foods.push_cleaned(chunk.highlight_food.as_deref());
        cost_tips.push_cleaned(chunk.cost_tip.as_deref());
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
    }
}

pub(crate) async fn get_place_reviews(
    State(pool): State<PgPool>,
    Path(place_id): Path<String>,
    Query(query): Query<PlaceReviewsQuery>,
) -> Result<Json<PlaceReviewsPage>, ApiError> {
    let place_id = place_id.trim().to_string();
    if place_id.is_empty() {
        return Err(ApiError::BadRequest(
            "place_id must not be empty".to_string(),
        ));
    }

    let offset = query.offset.unwrap_or(0);
    let limit = query
        .limit
        .unwrap_or(DEFAULT_PAGE_LIMIT)
        .clamp(1, MAX_PAGE_LIMIT);

    let place_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM places WHERE place_id = $1)")
            .bind(&place_id)
            .fetch_one(&pool)
            .await
            .map_err(|err| ApiError::Internal(err.to_string()))?;

    if !place_exists {
        return Err(ApiError::NotFound(format!(
            "Place '{place_id}' was not found"
        )));
    }

    let total_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*)::BIGINT \
         FROM reviews r \
         WHERE r.place_id = $1 \
           AND EXISTS (SELECT 1 FROM review_chunks rc WHERE rc.review_id = r.review_id)",
    )
    .bind(&place_id)
    .fetch_one(&pool)
    .await
    .map_err(|err| ApiError::Internal(err.to_string()))?;

    let review_rows = sqlx::query(
        "SELECT r.review_id, r.source_url, r.attribution, r.is_verified \
         FROM reviews r \
         WHERE r.place_id = $1 \
           AND EXISTS (SELECT 1 FROM review_chunks rc WHERE rc.review_id = r.review_id) \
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
        })
        .collect();

    let mut chunks_by_review: HashMap<String, Vec<ChunkRow>> = HashMap::new();
    if !reviews.is_empty() {
        let review_ids: Vec<String> = reviews.iter().map(|r| r.review_id.clone()).collect();
        let chunk_rows = sqlx::query(
            "SELECT review_id, cleaned_text, highlight_food, cost_tip, is_verified \
             FROM review_chunks \
             WHERE place_id = $1 AND review_id = ANY($2) \
             ORDER BY review_id ASC, chunk_index ASC, chunk_id ASC",
        )
        .bind(&place_id)
        .bind(&review_ids)
        .fetch_all(&pool)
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
                    is_verified: row.get("is_verified"),
                });
        }
    }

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
