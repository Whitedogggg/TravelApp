use std::collections::{BTreeSet, HashMap, HashSet};

use serde::{Deserialize, Serialize};

pub const ESTIMATE_COST_LABEL: &str = "Chi phí ước tính tham khảo (theo dữ liệu địa điểm + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.";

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

impl BudgetMode {
    /// ADR-0004 (amended): lodging is hard-filtered by BudgetMode; other PlaceTypes only score.
    pub fn allows_lodging_tier(self, tier: BudgetTier) -> bool {
        tier != self.opposite_tier()
    }

    /// The `BudgetTier` at the other end of this `BudgetMode`.
    pub fn opposite_tier(self) -> BudgetTier {
        match self {
            Self::Saving => BudgetTier::Comfort,
            Self::Comfort => BudgetTier::Saving,
        }
    }

    pub fn as_wire(self) -> &'static str {
        match self {
            Self::Saving => "saving",
            Self::Comfort => "comfort",
        }
    }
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

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TimeSlot {
    Morning,
    Lunch,
    Afternoon,
    Evening,
    Night,
}

impl TimeSlot {
    pub fn parse(raw: &str) -> Option<Self> {
        match raw {
            "morning" => Some(Self::Morning),
            "lunch" => Some(Self::Lunch),
            "afternoon" => Some(Self::Afternoon),
            "evening" => Some(Self::Evening),
            "night" => Some(Self::Night),
            _ => None,
        }
    }

    pub fn as_wire(self) -> &'static str {
        match self {
            Self::Morning => "morning",
            Self::Lunch => "lunch",
            Self::Afternoon => "afternoon",
            Self::Evening => "evening",
            Self::Night => "night",
        }
    }

    /// Earliest start (minutes since midnight): meals wait for their window, lodging for the night.
    fn earliest_start_mins(self) -> i32 {
        match self {
            Self::Morning => DAY_START_MINS,
            Self::Lunch => 11 * 60 + 30,
            Self::Afternoon => 12 * 60,
            Self::Evening => 17 * 60 + 30,
            Self::Night => 20 * 60,
        }
    }
}

const DAY_START_MINS: i32 = 8 * 60;
/// Morning stops end in time to reach lunch before 13:00; afternoon stops before dinner by 20:00.
const MORNING_END_MINS: i32 = 12 * 60 + 30;
const AFTERNOON_END_MINS: i32 = 19 * 60 + 30;

/// Travel time from the previous stop, by the same movement mode used for cost.
fn travel_mins(prev: Option<&PlaceRecord>, next: &PlaceRecord, budget_mode: BudgetMode) -> i32 {
    let Some(prev_place) = prev else { return 0 };
    let dist_km = haversine_km(prev_place.lat, prev_place.lng, next.lat, next.lng);
    let km_per_hour = match estimate_movement(prev, next, budget_mode).1 {
        MovementMode::None => return 0,
        MovementMode::Walking => 5.0,
        MovementMode::Motorbike => 25.0,
        MovementMode::PrivateCar => 30.0,
    };
    (dist_km / km_per_hour * 60.0).ceil() as i32
}

/// Start of `next` when leaving `prev` at `clock`: arrival, or later if its `TimeSlot` window opens later.
fn stop_start_mins(
    clock: i32,
    prev: Option<&PlaceRecord>,
    next: &PlaceRecord,
    time_slot: TimeSlot,
    budget_mode: BudgetMode,
) -> i32 {
    (clock + travel_mins(prev, next, budget_mode)).max(time_slot.earliest_start_mins())
}

fn format_clock(mins: i32) -> String {
    format!("{:02}:{:02}", (mins / 60) % 24, mins % 60)
}

/// Legacy seed rows carry only `est_cost` (price_max 0); `None` means the price is unknown.
pub fn resolve_price_range(
    raw_min: Option<i64>,
    raw_max: Option<i64>,
    est_cost: Option<i64>,
) -> (Option<i64>, Option<i64>) {
    match (raw_max, est_cost) {
        (None | Some(0), Some(est)) if est > 0 => (Some(est), Some(est)),
        _ => (raw_min, raw_max),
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
    /// `item_cost` is the per-person (or per-room for lodging) Place price; movement is per group.
    /// An unknown Place price adds nothing; the cost label says so.
    pub fn add_item(
        &mut self,
        place_type: PlaceType,
        item_cost: Option<i64>,
        movement_cost: i64,
        travelers: u8,
    ) {
        let item_cost = item_cost.unwrap_or(0);
        let travelers = i64::from(travelers);
        match place_type {
            PlaceType::Eating | PlaceType::Cafe => self.food += item_cost * travelers,
            PlaceType::Sightseeing => self.tickets += item_cost * travelers,
            PlaceType::Lodging => self.lodging += item_cost * rooms_for(travelers),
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

/// Two travelers share one room.
fn rooms_for(travelers: i64) -> i64 {
    (travelers + 1) / 2
}

pub const DEFAULT_TRAVELERS: u8 = 2;

fn default_travelers() -> u8 {
    DEFAULT_TRAVELERS
}

#[derive(Debug, Clone, Deserialize)]
pub struct GenerateItineraryRequest {
    pub destination_id: String,
    pub days: u8,
    #[serde(default = "default_travelers")]
    pub travelers: u8,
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
    #[serde(default = "default_travelers")]
    pub travelers: u8,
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
    pub time_slot: TimeSlot,
    /// Local "HH:MM" start, derived from day start, durations and travel time.
    pub start_time: String,
    pub place_id: String,
    pub name: String,
    pub place_type: PlaceType,
    pub budget_tier: BudgetTier,
    pub lat: f64,
    pub lng: f64,
    pub avg_duration_mins: i32,
    /// The duration is an ingestion default, not a stated one (shown as a general estimate).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub duration_is_estimate: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub est_cost: Option<i64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub price_min: Option<i64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub price_max: Option<i64>,
    pub movement_est_cost: i64,
    pub movement_mode: MovementMode,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub distance_from_prev_km: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cluster_id: Option<i32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub review_summary: Option<PlaceReviewSummary>,
    #[serde(default)]
    pub is_sample: bool,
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
    pub est_cost: Option<i64>,
    pub price_min: Option<i64>,
    pub price_max: Option<i64>,
    pub avg_duration_mins: i32,
    pub duration_is_estimate: bool,
    pub lat: f64,
    pub lng: f64,
    pub cluster_id: Option<i32>,
    pub tags: Vec<String>,
    pub is_sample: bool,
    pub review_chunks: Vec<ReviewChunkRecord>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SelectedSlot {
    pub time_slot: TimeSlot,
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
    clock_mins: i32,
    /// Extra (filler) stops still allowed today, so one day never eats every fresh Place.
    extra_stops_left: usize,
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
            clock_mins: DAY_START_MINS,
            extra_stops_left: 0,
        }
    }

    fn reset_day(&mut self, anchor: Option<&'a PlaceRecord>, extra_stops: usize) {
        self.day_used.clear();
        self.prev_stop = anchor;
        self.day_cluster_id = None;
        self.clock_mins = DAY_START_MINS;
        self.extra_stops_left = extra_stops;
    }

    fn scoring_context(&self) -> ScoringContext<'a> {
        ScoringContext {
            budget_mode: self.budget_mode,
            preferences: self.preferences,
            prev_stop: self.prev_stop,
            day_cluster_id: self.day_cluster_id,
        }
    }

    /// Adds the best next stop when it ends by `end_by_mins` (if given); returns whether one was added.
    fn push_slot(
        &mut self,
        slots: &mut Vec<SelectedSlot>,
        time_slot: TimeSlot,
        primary: &[&'a PlaceRecord],
        fallback: Option<&[&'a PlaceRecord]>,
        end_by_mins: Option<i32>,
    ) -> bool {
        self.pick_next(primary)
            .or_else(|| fallback.and_then(|candidates| self.pick_next(candidates)))
            .is_some_and(|place| self.try_add(slots, time_slot, place, end_by_mins))
    }

    /// Adds extra stops until the time budget runs out. Extras are optional, so they take only
    /// fresh Places that score well for the `BudgetMode` (scoring, never a tier filter).
    fn fill_slot(
        &mut self,
        slots: &mut Vec<SelectedSlot>,
        time_slot: TimeSlot,
        candidates: &[&'a PlaceRecord],
        end_by_mins: i32,
    ) {
        while self.extra_stops_left > 0 {
            let ctx = self.scoring_context();
            let fresh = rank_candidates(candidates, ctx).into_iter().find(|p| {
                !self.trip_used.contains(&p.place_id)
                    && !self.day_used.contains(&p.place_id)
                    && score_place(p, ctx) >= 0
            });
            match fresh {
                Some(place) if self.try_add(slots, time_slot, place, Some(end_by_mins)) => {
                    self.extra_stops_left -= 1;
                }
                _ => return,
            }
        }
    }

    fn try_add(
        &mut self,
        slots: &mut Vec<SelectedSlot>,
        time_slot: TimeSlot,
        place: &'a PlaceRecord,
        end_by_mins: Option<i32>,
    ) -> bool {
        let start = stop_start_mins(
            self.clock_mins,
            self.prev_stop,
            place,
            time_slot,
            self.budget_mode,
        );
        let end = start + place.avg_duration_mins;
        if end_by_mins.is_some_and(|end_by| end > end_by) {
            return false;
        }

        self.trip_used.insert(place.place_id.clone());
        self.day_used.insert(place.place_id.clone());
        slots.push(SelectedSlot {
            time_slot,
            place_id: place.place_id.clone(),
        });
        self.clock_mins = end;
        self.prev_stop = Some(place);
        if self.day_cluster_id.is_none() {
            self.day_cluster_id = place.cluster_id;
        }
        true
    }

    fn pick_next(&self, candidates: &[&'a PlaceRecord]) -> Option<&'a PlaceRecord> {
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
            // A Place appears at most once per Itinerary: never fall back to a used one.
            .or_else(|| {
                ranked.iter().copied().find(|p| {
                    !self.trip_used.contains(&p.place_id) && !self.day_used.contains(&p.place_id)
                })
            })?;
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

fn looks_like_email(token: &str) -> bool {
    let trimmed = token.trim_matches(|c: char| {
        !c.is_ascii_alphanumeric() && c != '@' && c != '.' && c != '_' && c != '-' && c != '+'
    });
    let Some((local, domain)) = trimmed.split_once('@') else {
        return false;
    };
    !local.is_empty() && domain.contains('.') && !domain.starts_with('.') && !domain.ends_with('.')
}

fn looks_like_phone(token: &str) -> bool {
    let digit_count = token.chars().filter(char::is_ascii_digit).count();
    if digit_count < 8 {
        return false;
    }
    token
        .chars()
        .all(|c| c.is_ascii_digit() || matches!(c, '+' | '-' | '.' | '(' | ')' | '/' | ','))
}

fn strip_compact_phone_runs(input: &str) -> String {
    let chars: Vec<char> = input.chars().collect();
    let mut out = String::with_capacity(input.len());
    let mut i = 0;

    while i < chars.len() {
        let is_phone_start = chars[i].is_ascii_digit()
            || (chars[i] == '+' && i + 1 < chars.len() && chars[i + 1].is_ascii_digit())
            || (chars[i] == '(' && i + 1 < chars.len() && chars[i + 1].is_ascii_digit());

        if is_phone_start {
            let mut j = i;
            let mut digits = 0usize;
            while j < chars.len() {
                // Do not bridge across range separators like "100.000 - 200.000".
                if chars[j] == ' '
                    && j + 2 < chars.len()
                    && chars[j + 1] == '-'
                    && chars[j + 2] == ' '
                {
                    break;
                }
                if chars[j].is_ascii_digit() {
                    digits += 1;
                    j += 1;
                } else if matches!(chars[j], '+' | '-' | '.' | ' ' | '(' | ')') {
                    j += 1;
                } else {
                    break;
                }
            }
            let candidate: String = chars[i..j].iter().collect();
            let trimmed_candidate = candidate.trim();
            let looks_like_vnd_thousands = trimmed_candidate.ends_with(".000");
            if digits >= 8 && !looks_like_vnd_thousands {
                if !out.ends_with(' ') && !out.is_empty() {
                    out.push(' ');
                }
                i = j;
                continue;
            }
        }

        out.push(chars[i]);
        i += 1;
    }

    out
}

const SENSITIVE_KV_PREFIXES: &[&str] = &[
    "email:",
    "email=",
    "mail:",
    "mail=",
    "phone:",
    "phone=",
    "tel:",
    "tel=",
    "sdt:",
    "sdt=",
    "mobile:",
    "mobile=",
    "user_id:",
    "user_id=",
    "userid:",
    "userid=",
    "traveler_id:",
    "traveler_id=",
    "device_id:",
    "device_id=",
    "authorization:",
    "authorization=",
    "bearer:",
    "bearer=",
    "token:",
    "token=",
    "password:",
    "password=",
    "secret:",
    "secret=",
    "cccd:",
    "cccd=",
    "cmnd:",
    "cmnd=",
    "passport:",
    "passport=",
    "ssn:",
    "ssn=",
    "name:",
    "name=",
    "full_name:",
    "full_name=",
];

fn is_sensitive_kv_token(token: &str) -> bool {
    let lower = token.to_ascii_lowercase();
    SENSITIVE_KV_PREFIXES
        .iter()
        .any(|prefix| lower.starts_with(prefix))
}

pub fn strip_pii(raw: &str) -> String {
    let without_phones = strip_compact_phone_runs(raw);
    let mut kept_tokens = Vec::new();
    let mut skip_next = false;

    for token in without_phones.split_whitespace() {
        if skip_next {
            skip_next = false;
            continue;
        }
        let lower = token.to_ascii_lowercase();
        if lower == "bearer" {
            skip_next = true;
            continue;
        }
        if is_sensitive_kv_token(token) || looks_like_email(token) || looks_like_phone(token) {
            continue;
        }
        kept_tokens.push(token);
    }

    kept_tokens.join(" ")
}

pub fn sanitize_preferences(raw: &[String]) -> Vec<String> {
    let cleaned: Vec<String> = raw
        .iter()
        .filter(|item| {
            let lower = item.trim().to_ascii_lowercase();
            !lower.starts_with("bearer ") && !is_sensitive_kv_token(item.trim())
        })
        .map(|item| strip_pii(item))
        .filter(|item| !item.is_empty())
        .collect();
    normalize_preferences(&cleaned)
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
    // reachable when Traveler preferences strongly favor them. The opposite tier is never
    // filtered out (only lodging is), so its penalty needs two preference matches plus a
    // same-cluster bonus to make an optional stop.
    let tier_score = match (ctx.budget_mode, place.budget_tier) {
        (_, tier) if tier == ctx.budget_mode.opposite_tier() => -50,
        (_, BudgetTier::Moderate) => 15,
        (BudgetMode::Saving, _) => 30,
        (BudgetMode::Comfort, _) => 35,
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

fn fresh_count(places: &[&PlaceRecord], trip_used: &HashSet<String>) -> usize {
    places
        .iter()
        .filter(|p| !trip_used.contains(&p.place_id))
        .count()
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
            // Unknown prices rank after known ones.
            BudgetMode::Saving => a
                .est_cost
                .unwrap_or(i64::MAX)
                .cmp(&b.est_cost.unwrap_or(i64::MAX))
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

    let preferences = sanitize_preferences(&request.preferences);
    let place_index: HashMap<&str, &PlaceRecord> =
        places.iter().map(|p| (p.place_id.as_str(), p)).collect();

    let mut days = Vec::with_capacity(selected_days.len());
    let mut total_breakdown = CostBreakdown::default();

    let mut prev_night_lodging: Option<&PlaceRecord> = None;
    for selected_day in selected_days {
        // Guardrail: hydrate every stop solely from DB records by place_id, never invent values.
        let day_lodging_anchor = selected_day
            .items
            .iter()
            .rev()
            .find_map(|slot| {
                place_index
                    .get(slot.place_id.as_str())
                    .copied()
                    .filter(|record| record.place_type == PlaceType::Lodging)
            })
            .or(prev_night_lodging);
        prev_night_lodging = day_lodging_anchor;
        // An N-day trip stays N-1 nights: drop any lodging stop on the last day (LLM output too).
        let is_last_day = selected_day.day_number >= request.days;
        let day_slots: Vec<&SelectedSlot> = selected_day
            .items
            .iter()
            .filter(|slot| {
                !is_last_day
                    || place_index
                        .get(slot.place_id.as_str())
                        .is_none_or(|record| record.place_type != PlaceType::Lodging)
            })
            .collect();

        let mut items = Vec::with_capacity(selected_day.items.len());
        let mut day_breakdown = CostBreakdown::default();
        let mut prev_record = day_lodging_anchor;
        let mut prev_item_record: Option<&PlaceRecord> = None;
        let mut clock_mins = DAY_START_MINS;

        for (idx, slot) in day_slots.into_iter().enumerate() {
            let record = place_index.get(slot.place_id.as_str()).copied()?;
            let start_mins = stop_start_mins(
                clock_mins,
                prev_record,
                record,
                slot.time_slot,
                request.budget_mode,
            );
            clock_mins = start_mins + record.avg_duration_mins;
            let (movement_est_cost, movement_mode) =
                estimate_movement(prev_record, record, request.budget_mode);
            let distance_from_prev_km = prev_item_record.map(|prev| {
                (haversine_km(prev.lat, prev.lng, record.lat, record.lng) * 100.0).round() / 100.0
            });
            day_breakdown.add_item(
                record.place_type,
                record.est_cost,
                movement_est_cost,
                request.travelers,
            );

            items.push(ItineraryItem {
                order: (idx + 1) as u16,
                time_slot: slot.time_slot,
                start_time: format_clock(start_mins),
                place_id: record.place_id.clone(),
                name: record.name.clone(),
                place_type: record.place_type,
                budget_tier: record.budget_tier,
                lat: record.lat,
                lng: record.lng,
                avg_duration_mins: record.avg_duration_mins,
                duration_is_estimate: record.duration_is_estimate,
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
                is_sample: record.is_sample,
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
    let unknown_price_places: HashSet<&str> = days
        .iter()
        .flat_map(|d| &d.items)
        .filter(|i| i.est_cost.is_none())
        .map(|i| i.place_id.as_str())
        .collect();
    let unknown_price_note = match unknown_price_places.len() {
        0 => String::new(),
        n => format!(" Chưa gồm {n} địa điểm chưa rõ giá."),
    };

    Some(Itinerary {
        destination_id: request.destination_id.trim().to_string(),
        destination_name,
        days_count: request.days,
        travelers: request.travelers,
        budget_mode: request.budget_mode,
        preferences,
        currency: "VND".to_string(),
        total_est_cost,
        cost_breakdown: total_breakdown,
        est_cost_is_estimate: true,
        cost_label: format!(
            "{ESTIMATE_COST_LABEL} Tổng cho {} người.{unknown_price_note}",
            request.travelers,
        ),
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
            "Lưu ý chất lượng nguồn: Một số địa điểm trong lịch trình chưa có Review hoặc chỉ có Review tham khảo chưa kiểm chứng; hãy kiểm tra lại thông tin thực tế trước khi đi.".to_string(),
        ),
        (true, false) => Some(
            "Lưu ý chất lượng nguồn: Review hiện tại là nguồn tham khảo chưa kiểm chứng; chi phí và trải nghiệm thực tế có thể thay đổi.".to_string(),
        ),
        (false, true) => Some(
            "Lưu ý chất lượng nguồn: Một số địa điểm trong lịch trình chưa có Review từ nguồn; các thông tin chưa rõ được bỏ qua thay vì suy đoán.".to_string(),
        ),
        (false, false) => None,
    }
}

pub fn build_grounded_itinerary(
    request: &GenerateItineraryRequest,
    destination_name: String,
    places: &[PlaceRecord],
) -> Option<Itinerary> {
    let selected_days = plan_grounded_days(request, places)?;
    hydrate_selected_itinerary(request, destination_name, places, &selected_days)
}

/// Most days (up to `cap`) the deterministic planner fills without repeating a Place: every day
/// takes one fresh meal and one fresh sightseeing/cafe stop, so the smaller pool sets the limit.
/// 0 when not even one day fits. `places` must already be lodging-filtered.
pub fn max_itinerary_days(places: &[PlaceRecord], cap: u8) -> u8 {
    let count = |types: &[PlaceType]| {
        places
            .iter()
            .filter(|p| types.contains(&p.place_type))
            .count()
    };
    // shortcut: ignores time windows (a stop longer than a half-day never fits); fine while
    // durations stay under ~4 h, revisit if such Places are ingested.
    let days = count(&[PlaceType::Eating]).min(count(&[PlaceType::Sightseeing, PlaceType::Cafe]));
    u8::try_from(days).unwrap_or(u8::MAX).min(cap)
}

/// ADR-0004 (amended): drops lodging outside the `BudgetMode`. Returns true when that removed
/// every lodging, so a multi-day trip has no allowed night stop.
pub fn retain_allowed_lodging(places: &mut Vec<PlaceRecord>, budget_mode: BudgetMode) -> bool {
    let is_lodging = |p: &PlaceRecord| p.place_type == PlaceType::Lodging;
    let had_lodging = places.iter().any(is_lodging);
    places.retain(|p| !is_lodging(p) || budget_mode.allows_lodging_tier(p.budget_tier));
    had_lodging && !places.iter().any(is_lodging)
}

pub(crate) fn plan_grounded_days(
    request: &GenerateItineraryRequest,
    places: &[PlaceRecord],
) -> Option<Vec<SelectedDaySlots>> {
    if places.is_empty() {
        return None;
    }

    let preferences = sanitize_preferences(&request.preferences);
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
        // Fair share of fresh sightseeing per remaining day; the first morning stop is not extra.
        let fresh_sightseeing = fresh_count(&sightseeing, &ctx.trip_used);

        let days_left = usize::from(request.days - day_number + 1);
        ctx.reset_day(
            chosen_lodging,
            fresh_sightseeing.div_ceil(days_left).saturating_sub(1),
        );
        let mut planned_slots: Vec<SelectedSlot> = Vec::new();

        // Sightseeing count adapts to durations: fill each half-day until the next meal window.
        let (morning, afternoon) = (TimeSlot::Morning, TimeSlot::Afternoon);
        let slots = &mut planned_slots;
        ctx.push_slot(slots, morning, &sightseeing, None, Some(MORNING_END_MINS));
        ctx.fill_slot(slots, morning, &sightseeing, MORNING_END_MINS);
        ctx.push_slot(slots, TimeSlot::Lunch, &eating, None, None);
        // Optional stops never take what a later day needs (one sightseeing, one lunch each),
        // since a repeat may not fill the gap.
        let later_days = usize::from(request.days - day_number);
        let afternoon_end = Some(AFTERNOON_END_MINS);
        // The afternoon stop is this day's activity when the morning had none; otherwise it is
        // optional and only takes a sightseeing/cafe Place that no later day needs.
        let had_activity = !slots.is_empty() && slots[0].time_slot == morning;
        let fresh_activities =
            fresh_count(&sightseeing, &ctx.trip_used) + fresh_count(&cafes, &ctx.trip_used);
        if !had_activity || fresh_activities > later_days {
            let spare_sightseeing =
                !had_activity || fresh_count(&sightseeing, &ctx.trip_used) > later_days;
            let afternoon_fallback = spare_sightseeing.then_some(sightseeing.as_slice());
            ctx.push_slot(slots, afternoon, &cafes, afternoon_fallback, afternoon_end);
        }
        ctx.fill_slot(slots, afternoon, &sightseeing, AFTERNOON_END_MINS);
        if fresh_count(&eating, &ctx.trip_used) > later_days {
            ctx.push_slot(slots, TimeSlot::Evening, &eating, None, None);
        }
        if let Some(lodging_place) = chosen_lodging.filter(|_| day_number < request.days) {
            planned_slots.push(SelectedSlot {
                time_slot: TimeSlot::Night,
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

    Some(selected_days)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hydrate_selected_itinerary_sanitizes_pii_in_preferences_directly() {
        let req = GenerateItineraryRequest {
            destination_id: "da-lat".to_string(),
            days: 1,
            travelers: DEFAULT_TRAVELERS,
            budget_mode: BudgetMode::Saving,
            preferences: vec![
                "good_food".to_string(),
                "email:alice@example.com".to_string(),
                "0912345678".to_string(),
                "Bearer secret-token".to_string(),
            ],
            radius_km: None,
            center_lat: None,
            center_lng: None,
            place_types: vec![],
            budget_tiers: vec![],
        };
        let place = PlaceRecord {
            place_id: "dl-p1".to_string(),
            name: "Quán Test".to_string(),
            place_type: PlaceType::Eating,
            budget_tier: BudgetTier::Saving,
            est_cost: Some(35_000),
            price_min: Some(30_000),
            price_max: Some(40_000),
            avg_duration_mins: 45,
            duration_is_estimate: false,
            lat: 11.94,
            lng: 108.43,
            cluster_id: Some(1),
            tags: vec!["good_food".to_string()],
            is_sample: false,
            review_chunks: vec![],
        };
        let selected = vec![SelectedDaySlots {
            day_number: 1,
            items: vec![SelectedSlot {
                time_slot: TimeSlot::Lunch,
                place_id: "dl-p1".to_string(),
            }],
        }];
        let itinerary = hydrate_selected_itinerary(&req, "Đà Lạt".to_string(), &[place], &selected)
            .expect("hydrated");
        assert_eq!(itinerary.preferences, vec!["good_food".to_string()]);
    }
}
