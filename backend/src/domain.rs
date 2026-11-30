use std::collections::{BTreeSet, HashMap, HashSet};

use serde::{Deserialize, Serialize};

pub const ESTIMATE_COST_LABEL: &str = "Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.";

const PREF_REST: &str = "rest";
const PREF_LESS_TRAVEL: &str = "less_travel";
const PREF_LODGING_QUALITY: &str = "lodging_quality";
const PREF_TOTAL_COMFORT: &str = "total_comfort";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BudgetMode {
    Saving,
    Comfort,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BudgetTier {
    Saving,
    Moderate,
    Comfort,
}

impl BudgetTier {
    pub fn parse(raw: &str) -> Option<Self> {
        match raw {
            "saving" => Some(Self::Saving),
            "moderate" => Some(Self::Moderate),
            "comfort" => Some(Self::Comfort),
            _ => None,
        }
    }

    pub fn as_wire(self) -> &'static str {
        match self {
            Self::Saving => "saving",
            Self::Moderate => "moderate",
            Self::Comfort => "comfort",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PlaceType {
    Eating,
    Sightseeing,
    Lodging,
    Cafe,
}

impl PlaceType {
    pub fn parse(raw: &str) -> Option<Self> {
        match raw {
            "eating" => Some(Self::Eating),
            "sightseeing" => Some(Self::Sightseeing),
            "lodging" => Some(Self::Lodging),
            "cafe" => Some(Self::Cafe),
            _ => None,
        }
    }

    pub fn as_wire(self) -> &'static str {
        match self {
            Self::Eating => "eating",
            Self::Sightseeing => "sightseeing",
            Self::Lodging => "lodging",
            Self::Cafe => "cafe",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MovementMode {
    None,
    Walking,
    Motorbike,
    PrivateCar,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ReviewVerificationStatus {
    Verified,
    Unverified,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReviewSource {
    pub source_url: String,
    pub attribution: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PlaceReviewSummary {
    pub summary: String,
    pub chunk_count: usize,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub highlighted_foods: Vec<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub cost_tips: Vec<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub experience_notes: Vec<String>,
    pub verification_status: ReviewVerificationStatus,
    pub sources: Vec<ReviewSource>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct CostBreakdown {
    pub food: i64,
    pub tickets: i64,
    pub movement: i64,
    pub lodging: i64,
}

impl CostBreakdown {
    pub fn add_item(&mut self, place_type: PlaceType, item_cost: i64, movement_cost: i64) {
        match place_type {
            PlaceType::Eating | PlaceType::Cafe => self.food += item_cost,
            PlaceType::Sightseeing => self.tickets += item_cost,
            PlaceType::Lodging => self.lodging += item_cost,
        }
        self.movement += movement_cost;
    }

    pub fn merge(&mut self, other: &Self) {
        self.food += other.food;
        self.tickets += other.tickets;
        self.movement += other.movement;
        self.lodging += other.lodging;
    }

    pub fn total(&self) -> i64 {
        self.food + self.tickets + self.movement + self.lodging
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct GenerateItineraryRequest {
    pub destination_id: String,
    pub days: u8,
    pub budget_mode: BudgetMode,
    #[serde(default)]
    pub preferences: Vec<String>,
    #[serde(default)]
    pub radius_km: Option<f64>,
    #[serde(default)]
    pub center_lat: Option<f64>,
    #[serde(default)]
    pub center_lng: Option<f64>,
    #[serde(default)]
    pub place_types: Vec<PlaceType>,
    #[serde(default)]
    pub budget_tiers: Vec<BudgetTier>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Itinerary {
    pub destination_id: String,
    pub destination_name: String,
    pub days_count: u8,
    pub budget_mode: BudgetMode,
    pub preferences: Vec<String>,
    pub currency: String,
    pub total_est_cost: i64,
    pub cost_breakdown: CostBreakdown,
    pub est_cost_is_estimate: bool,
    pub cost_label: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_quality_note: Option<String>,
    pub days: Vec<ItineraryDay>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ItineraryDay {
    pub day_number: u8,
    pub day_est_cost: i64,
    pub cost_breakdown: CostBreakdown,
    pub items: Vec<ItineraryItem>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ItineraryItem {
    pub order: u16,
    pub time_slot: String,
    pub place_id: String,
    pub name: String,
    pub place_type: PlaceType,
    pub budget_tier: BudgetTier,
    pub lat: f64,
    pub lng: f64,
    pub avg_duration_mins: i32,
    pub est_cost: i64,
    pub price_min: i64,
    pub price_max: i64,
    pub movement_est_cost: i64,
    pub movement_mode: MovementMode,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub distance_from_prev_km: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cluster_id: Option<i32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub review_summary: Option<PlaceReviewSummary>,
}

#[derive(Debug, Clone)]
pub struct ReviewChunkRecord {
    pub cleaned_text: String,
    pub highlight_food: Option<String>,
    pub cost_tip: Option<String>,
    pub experience_note: Option<String>,
    pub source_url: String,
    pub attribution: String,
    pub is_verified: bool,
}

#[derive(Debug, Clone)]
pub struct PlaceRecord {
    pub place_id: String,
    pub name: String,
    pub place_type: PlaceType,
    pub budget_tier: BudgetTier,
    pub est_cost: i64,
    pub price_min: i64,
    pub price_max: i64,
    pub avg_duration_mins: i32,
    pub lat: f64,
    pub lng: f64,
    pub cluster_id: Option<i32>,
    pub tags: Vec<String>,
    pub review_chunks: Vec<ReviewChunkRecord>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SelectedSlot {
    pub time_slot: String,
    pub place_id: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SelectedDaySlots {
    pub day_number: u8,
    pub items: Vec<SelectedSlot>,
}

#[derive(Clone, Copy)]
struct ScoringContext<'a> {
    budget_mode: BudgetMode,
    preferences: &'a [String],
    prev_stop: Option<&'a PlaceRecord>,
    day_cluster_id: Option<i32>,
}

struct DaySelectionContext<'a> {
    budget_mode: BudgetMode,
    preferences: &'a [String],
    prev_stop: Option<&'a PlaceRecord>,
    day_cluster_id: Option<i32>,
    trip_used: HashSet<String>,
    day_used: HashSet<String>,
}

impl<'a> DaySelectionContext<'a> {
    fn new(budget_mode: BudgetMode, preferences: &'a [String]) -> Self {
        Self {
            budget_mode,
            preferences,
            prev_stop: None,
            day_cluster_id: None,
            trip_used: HashSet::new(),
            day_used: HashSet::new(),
        }
    }

    fn reset_day(&mut self, anchor: Option<&'a PlaceRecord>) {
        self.day_used.clear();
        self.prev_stop = anchor;
        self.day_cluster_id = None;
    }

    fn scoring_context(&self) -> ScoringContext<'a> {
        ScoringContext {
            budget_mode: self.budget_mode,
            preferences: self.preferences,
            prev_stop: self.prev_stop,
            day_cluster_id: self.day_cluster_id,
        }
    }

    fn push_slot(
        &mut self,
        slots: &mut Vec<SelectedSlot>,
        time_slot: &'static str,
        primary: &[&'a PlaceRecord],
        fallback: Option<&[&'a PlaceRecord]>,
    ) {
        let picked = self
            .pick_next(primary)
            .or_else(|| fallback.and_then(|candidates| self.pick_next(candidates)));

        if let Some(place) = picked {
            slots.push(SelectedSlot {
                time_slot: time_slot.to_string(),
                place_id: place.place_id.clone(),
            });
            self.prev_stop = Some(place);
            if self.day_cluster_id.is_none() {
                self.day_cluster_id = place.cluster_id;
            }
        }
    }

    fn pick_next(&mut self, candidates: &[&'a PlaceRecord]) -> Option<&'a PlaceRecord> {
        let ctx = self.scoring_context();
        let ranked = rank_candidates(candidates, ctx);
        let fits_mode = |place: &&PlaceRecord| score_place(place, ctx) >= 0;
        let chosen = ranked
            .iter()
            .copied()
            .find(|p| {
                !self.trip_used.contains(&p.place_id)
                    && !self.day_used.contains(&p.place_id)
                    && fits_mode(p)
            })
            .or_else(|| {
                ranked
                    .iter()
                    .copied()
                    .find(|p| !self.day_used.contains(&p.place_id) && fits_mode(p))
            })
            .or_else(|| {
                ranked.iter().copied().find(|p| {
                    !self.trip_used.contains(&p.place_id) && !self.day_used.contains(&p.place_id)
                })
            })
            .or_else(|| {
                ranked
                    .iter()
                    .copied()
                    .find(|p| !self.day_used.contains(&p.place_id))
            })?;

        self.trip_used.insert(chosen.place_id.clone());
        self.day_used.insert(chosen.place_id.clone());
        Some(chosen)
    }
}

pub fn normalize_preferences(preferences: &[String]) -> Vec<String> {
    let unique: BTreeSet<String> = preferences
        .iter()
        .map(|p| p.trim().to_string())
        .filter(|p| !p.is_empty())
        .collect();
    unique.into_iter().collect()
}

pub fn normalize_whitespace(raw: &str) -> String {
    let filtered: String = raw
        .chars()
        .map(|ch| {
            if ch.is_control() || matches!(ch, '\u{200B}'..='\u{200D}' | '\u{FEFF}') {
                ' '
            } else {
                ch
            }
        })
        .collect();

    filtered.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn is_social_hashtag(token: &str) -> bool {
    let Some(rest) = token.strip_prefix('#') else {
        return false;
    };
    rest.chars().any(char::is_alphabetic)
}

pub fn clean_review_text(raw: &str) -> String {
    normalize_whitespace(raw)
        .split_whitespace()
        .filter(|token| !is_social_hashtag(token))
        .collect::<Vec<_>>()
        .join(" ")
}

pub(crate) struct UniqueCleanList {
    pub(crate) items: Vec<String>,
    seen: HashSet<String>,
    limit: usize,
}

impl UniqueCleanList {
    pub(crate) fn new(limit: usize) -> Self {
        Self {
            items: Vec::new(),
            seen: HashSet::new(),
            limit,
        }
    }

    pub(crate) fn push_cleaned(&mut self, raw: Option<&str>) {
        if self.items.len() >= self.limit {
            return;
        }
        let Some(raw_text) = raw else {
            return;
        };
        let cleaned = clean_review_text(raw_text);
        if cleaned.is_empty() {
            return;
        }
        if self.seen.insert(cleaned.to_lowercase()) {
            self.items.push(cleaned);
        }
    }
}

fn chunk_relevance_score(
    chunk: &ReviewChunkRecord,
    budget_mode: BudgetMode,
    preferences: &[String],
) -> i32 {
    let mut score = 0;
    if chunk.is_verified {
        score += 2;
    }
    if budget_mode == BudgetMode::Saving && chunk.cost_tip.is_some() {
        score += 4;
    }
    if preferences.iter().any(|p| p == "good_food") && chunk.highlight_food.is_some() {
        score += 4;
    }
    if preferences.iter().any(|p| {
        matches!(
            p.as_str(),
            PREF_REST | PREF_LESS_TRAVEL | PREF_LODGING_QUALITY | PREF_TOTAL_COMFORT | "nice_views"
        )
    }) && chunk.experience_note.is_some()
    {
        score += 3;
    }
    score
}

fn summarize_place_reviews(
    chunks: &[ReviewChunkRecord],
    budget_mode: BudgetMode,
    preferences: &[String],
) -> Option<PlaceReviewSummary> {
    const MAX_SUMMARY_CHUNKS: usize = 2;
    const MAX_HIGHLIGHTS: usize = 3;
    const MAX_SOURCES: usize = 3;

    let mut ordered_chunks: Vec<&ReviewChunkRecord> = chunks.iter().collect();
    ordered_chunks.sort_by(|a, b| {
        chunk_relevance_score(b, budget_mode, preferences).cmp(&chunk_relevance_score(
            a,
            budget_mode,
            preferences,
        ))
    });

    let mut seen_chunks = HashSet::new();
    let mut unique_texts = Vec::new();
    let mut chunk_count = 0usize;

    let mut highlighted_foods = UniqueCleanList::new(MAX_HIGHLIGHTS);
    let mut cost_tips = UniqueCleanList::new(MAX_HIGHLIGHTS);
    let mut experience_notes = UniqueCleanList::new(MAX_HIGHLIGHTS);
    let mut seen_sources = HashSet::new();
    let mut sources = Vec::new();
    let mut all_verified = true;

    for chunk in ordered_chunks {
        let cleaned = clean_review_text(&chunk.cleaned_text);
        if cleaned.is_empty() {
            continue;
        }
        let chunk_key = cleaned.to_lowercase();
        if seen_chunks.insert(chunk_key) {
            chunk_count += 1;
            if unique_texts.len() < MAX_SUMMARY_CHUNKS {
                unique_texts.push(cleaned);
            }
        }

        all_verified &= chunk.is_verified;

        highlighted_foods.push_cleaned(chunk.highlight_food.as_deref());
        cost_tips.push_cleaned(chunk.cost_tip.as_deref());
        experience_notes.push_cleaned(chunk.experience_note.as_deref());

        let url = chunk.source_url.trim().trim_end_matches('/');
        let attribution = normalize_whitespace(&chunk.attribution);
        if sources.len() < MAX_SOURCES
            && !url.is_empty()
            && !attribution.is_empty()
            && seen_sources.insert(url.to_lowercase())
        {
            sources.push(ReviewSource {
                source_url: url.to_string(),
                attribution,
            });
        }
    }

    if chunk_count == 0 || sources.is_empty() {
        return None;
    }

    Some(PlaceReviewSummary {
        summary: unique_texts.join(" "),
        chunk_count,
        highlighted_foods: highlighted_foods.items,
        cost_tips: cost_tips.items,
        experience_notes: experience_notes.items,
        verification_status: if all_verified {
            ReviewVerificationStatus::Verified
        } else {
            ReviewVerificationStatus::Unverified
        },
        sources,
    })
}

fn haversine_km(lat1: f64, lng1: f64, lat2: f64, lng2: f64) -> f64 {
    const EARTH_RADIUS_KM: f64 = 6371.0;
    let d_lat = (lat2 - lat1).to_radians();
    let d_lng = (lng2 - lng1).to_radians();
    let a = (d_lat / 2.0).sin().powi(2)
        + lat1.to_radians().cos() * lat2.to_radians().cos() * (d_lng / 2.0).sin().powi(2);
    let c = 2.0 * a.sqrt().atan2((1.0 - a).sqrt());
    EARTH_RADIUS_KM * c
}

fn round_up_1000(amount: f64) -> i64 {
    let vnd = amount.ceil() as i64;
    if vnd <= 0 {
        0
    } else {
        ((vnd + 999) / 1000) * 1000
    }
}

fn estimate_movement(
    prev: Option<&PlaceRecord>,
    next: &PlaceRecord,
    budget_mode: BudgetMode,
) -> (i64, MovementMode) {
    let Some(prev) = prev else {
        return (0, MovementMode::None);
    };
    let dist_km = haversine_km(prev.lat, prev.lng, next.lat, next.lng);
    if dist_km < 0.05 {
        return (0, MovementMode::None);
    }

    match budget_mode {
        BudgetMode::Saving => {
            if dist_km <= 0.8 {
                (0, MovementMode::Walking)
            } else {
                let fare = round_up_1000(dist_km * 7_000.0).max(12_000);
                (fare, MovementMode::Motorbike)
            }
        }
        BudgetMode::Comfort => {
            if dist_km <= 0.3 {
                (0, MovementMode::Walking)
            } else {
                let fare = round_up_1000(dist_km * 18_000.0).max(35_000);
                (fare, MovementMode::PrivateCar)
            }
        }
    }
}

fn score_place(place: &PlaceRecord, ctx: ScoringContext<'_>) -> i32 {
    // Score priorities without conflating BudgetTier with BudgetMode: cross-tier places stay
    // reachable when Traveler preferences strongly favor them.
    let tier_score = match (ctx.budget_mode, place.budget_tier) {
        (BudgetMode::Saving, BudgetTier::Saving) => 30,
        (BudgetMode::Saving, BudgetTier::Moderate) => 15,
        (BudgetMode::Saving, BudgetTier::Comfort) => -35,
        (BudgetMode::Comfort, BudgetTier::Comfort) => 35,
        (BudgetMode::Comfort, BudgetTier::Moderate) => 15,
        (BudgetMode::Comfort, BudgetTier::Saving) => -35,
    };

    let pref_matches = ctx
        .preferences
        .iter()
        .filter(|pref| place.tags.iter().any(|tag| tag == *pref))
        .count() as i32;

    // Comfort inherently prioritizes rest, unhurried pace, and quality even without extra tags.
    let comfort_intrinsic_bonus = if ctx.budget_mode == BudgetMode::Comfort {
        let quality_tags = place
            .tags
            .iter()
            .filter(|t| {
                matches!(
                    t.as_str(),
                    PREF_REST | PREF_TOTAL_COMFORT | PREF_LODGING_QUALITY
                )
            })
            .count() as i32;
        let unhurried_bonus = i32::from(place.avg_duration_mins >= 75) * 4;
        quality_tags * 6 + unhurried_bonus
    } else {
        0
    };

    // Group stops within the same day's PostGIS spatial cluster to reduce cross-town zig-zagging.
    let same_cluster_bonus = match (ctx.day_cluster_id, place.cluster_id) {
        (Some(day_cluster), Some(place_cluster)) if day_cluster == place_cluster => {
            if ctx.preferences.iter().any(|p| p == PREF_LESS_TRAVEL) {
                35
            } else {
                25
            }
        }
        _ => 0,
    };

    let distance_penalty = ctx.prev_stop.map_or(0, |prev| {
        let dist_km = haversine_km(prev.lat, prev.lng, place.lat, place.lng);
        let base_weight = match ctx.budget_mode {
            BudgetMode::Saving => 3.0,
            BudgetMode::Comfort => 1.0,
        };
        let less_travel_weight = if ctx.preferences.iter().any(|p| p == PREF_LESS_TRAVEL) {
            4.0
        } else {
            0.0
        };
        (dist_km * (base_weight + less_travel_weight)).round() as i32
    });

    tier_score + pref_matches * 20 + comfort_intrinsic_bonus + same_cluster_bonus - distance_penalty
}

fn places_of_type(places: &[PlaceRecord], place_type: PlaceType) -> Vec<&PlaceRecord> {
    places
        .iter()
        .filter(|place| place.place_type == place_type)
        .collect()
}

fn rank_candidates<'a>(
    candidates: &[&'a PlaceRecord],
    ctx: ScoringContext<'_>,
) -> Vec<&'a PlaceRecord> {
    let mut ranked = candidates.to_vec();
    ranked.sort_by(|a, b| {
        let score_cmp = score_place(b, ctx).cmp(&score_place(a, ctx));
        if score_cmp != std::cmp::Ordering::Equal {
            return score_cmp;
        }
        match ctx.budget_mode {
            BudgetMode::Saving => a
                .est_cost
                .cmp(&b.est_cost)
                .then_with(|| a.place_id.cmp(&b.place_id)),
            // In comfort mode, break ties by unhurried duration/quality rather than higher price.
            BudgetMode::Comfort => b
                .avg_duration_mins
                .cmp(&a.avg_duration_mins)
                .then_with(|| a.place_id.cmp(&b.place_id)),
        }
    });
    ranked
}

pub fn hydrate_selected_itinerary(
    request: &GenerateItineraryRequest,
    destination_name: String,
    places: &[PlaceRecord],
    selected_days: &[SelectedDaySlots],
) -> Option<Itinerary> {
    if places.is_empty() || selected_days.is_empty() {
        return None;
    }

    let preferences = normalize_preferences(&request.preferences);
    let place_index: HashMap<&str, &PlaceRecord> =
        places.iter().map(|p| (p.place_id.as_str(), p)).collect();

    let mut days = Vec::with_capacity(selected_days.len());
    let mut total_breakdown = CostBreakdown::default();

    for selected_day in selected_days {
        // Guardrail: hydrate every stop solely from DB records by place_id, never invent values.
        let day_lodging_anchor = selected_day.items.iter().rev().find_map(|slot| {
            place_index
                .get(slot.place_id.as_str())
                .copied()
                .filter(|record| record.place_type == PlaceType::Lodging)
        });

        let mut items = Vec::with_capacity(selected_day.items.len());
        let mut day_breakdown = CostBreakdown::default();
        let mut prev_record = day_lodging_anchor;
        let mut prev_item_record: Option<&PlaceRecord> = None;

        for (idx, slot) in selected_day.items.iter().enumerate() {
            let record = place_index.get(slot.place_id.as_str()).copied()?;
            let (movement_est_cost, movement_mode) =
                estimate_movement(prev_record, record, request.budget_mode);
            let distance_from_prev_km = prev_item_record.map(|prev| {
                (haversine_km(prev.lat, prev.lng, record.lat, record.lng) * 100.0).round() / 100.0
            });
            day_breakdown.add_item(record.place_type, record.est_cost, movement_est_cost);

            items.push(ItineraryItem {
                order: (idx + 1) as u16,
                time_slot: slot.time_slot.clone(),
                place_id: record.place_id.clone(),
                name: record.name.clone(),
                place_type: record.place_type,
                budget_tier: record.budget_tier,
                lat: record.lat,
                lng: record.lng,
                avg_duration_mins: record.avg_duration_mins,
                est_cost: record.est_cost,
                price_min: record.price_min,
                price_max: record.price_max,
                movement_est_cost,
                movement_mode,
                distance_from_prev_km,
                cluster_id: record.cluster_id,
                review_summary: summarize_place_reviews(
                    &record.review_chunks,
                    request.budget_mode,
                    &preferences,
                ),
            });
            prev_record = Some(record);
            prev_item_record = Some(record);
        }

        if items.is_empty() {
            return None;
        }

        let day_est_cost = day_breakdown.total();
        total_breakdown.merge(&day_breakdown);

        days.push(ItineraryDay {
            day_number: selected_day.day_number,
            day_est_cost,
            cost_breakdown: day_breakdown,
            items,
        });
    }

    let total_est_cost = total_breakdown.total();
    let source_quality_note = compute_itinerary_source_quality_note(&days);

    Some(Itinerary {
        destination_id: request.destination_id.trim().to_string(),
        destination_name,
        days_count: request.days,
        budget_mode: request.budget_mode,
        preferences,
        currency: "VND".to_string(),
        total_est_cost,
        cost_breakdown: total_breakdown,
        est_cost_is_estimate: true,
        cost_label: ESTIMATE_COST_LABEL.to_string(),
        source_quality_note,
        days,
    })
}

fn compute_itinerary_source_quality_note(days: &[ItineraryDay]) -> Option<String> {
    let mut missing_reviews = 0usize;
    let mut unverified_reviews = 0usize;

    for day in days {
        for item in &day.items {
            match &item.review_summary {
                None => missing_reviews += 1,
                Some(summary)
                    if summary.verification_status == ReviewVerificationStatus::Unverified =>
                {
                    unverified_reviews += 1;
                }
                Some(_) => {}
            }
        }
    }

    match (unverified_reviews > 0, missing_reviews > 0) {
        (true, true) => Some(
            "Lưu ý chất lượng nguồn: Một số Place trong Itinerary chưa có Review hoặc chỉ có dữ liệu Review tham khảo chưa kiểm chứng (unverified); hãy kiểm tra lại thông tin thực tế trước khi đi.".to_string(),
        ),
        (true, false) => Some(
            "Lưu ý chất lượng nguồn: Dữ liệu Review hiện tại là nguồn tham khảo chưa kiểm chứng (unverified); chi phí và trải nghiệm thực tế có thể thay đổi.".to_string(),
        ),
        (false, true) => Some(
            "Lưu ý chất lượng nguồn: Một số Place trong Itinerary chưa có dữ liệu Review từ nguồn; các thông tin chưa rõ được bỏ qua thay vì suy đoán.".to_string(),
        ),
        (false, false) => None,
    }
}

pub fn build_grounded_itinerary(
    request: &GenerateItineraryRequest,
    destination_name: String,
    places: &[PlaceRecord],
) -> Option<Itinerary> {
    if places.is_empty() {
        return None;
    }

    let preferences = normalize_preferences(&request.preferences);
    let sightseeing = places_of_type(places, PlaceType::Sightseeing);
    let eating = places_of_type(places, PlaceType::Eating);
    let cafes = places_of_type(places, PlaceType::Cafe);
    let lodging = places_of_type(places, PlaceType::Lodging);

    let lodging_ctx = ScoringContext {
        budget_mode: request.budget_mode,
        preferences: &preferences,
        prev_stop: None,
        day_cluster_id: None,
    };
    let chosen_lodging = rank_candidates(&lodging, lodging_ctx).first().copied();

    let mut ctx = DaySelectionContext::new(request.budget_mode, &preferences);
    let mut selected_days = Vec::with_capacity(request.days as usize);

    for day_number in 1..=request.days {
        ctx.reset_day(chosen_lodging);
        let mut planned_slots: Vec<SelectedSlot> = Vec::new();

        ctx.push_slot(&mut planned_slots, "morning", &sightseeing, None);
        ctx.push_slot(&mut planned_slots, "lunch", &eating, None);
        ctx.push_slot(&mut planned_slots, "afternoon", &cafes, Some(&sightseeing));
        ctx.push_slot(&mut planned_slots, "evening", &eating, None);
        if let Some(lodging_place) = chosen_lodging {
            planned_slots.push(SelectedSlot {
                time_slot: "night".to_string(),
                place_id: lodging_place.place_id.clone(),
            });
        }

        if planned_slots.is_empty() {
            return None;
        }

        selected_days.push(SelectedDaySlots {
            day_number,
            items: planned_slots,
        });
    }

    hydrate_selected_itinerary(request, destination_name, places, &selected_days)
}
