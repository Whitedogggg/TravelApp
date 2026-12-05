use std::fmt;
use std::future::Future;
use std::path::Path;
use std::pin::Pin;

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SourceKind {
    CuratedPermittedFeed,
    YouTubeDataApiV3,
    OsmOverpass,
}

impl SourceKind {
    pub fn parse_permitted(raw: &str) -> Result<Self, IngestionError> {
        let normalized = raw.trim().to_ascii_lowercase();
        match normalized.as_str() {
            "curated_feed" | "curated_permitted_feed" | "partner_json" => {
                Ok(Self::CuratedPermittedFeed)
            }
            "youtube_data_api_v3" | "youtube_api" => Ok(Self::YouTubeDataApiV3),
            "osm_overpass" | "overpass_api" => Ok(Self::OsmOverpass),
            other => Err(IngestionError::RejectedUnpermittedSource(format!(
                "source_kind '{other}' is not a permitted official API or curated feed"
            ))),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum IngestionError {
    RejectedUnpermittedSource(String),
    InvalidInput(String),
    HttpError(String),
    DatabaseError(String),
}

impl fmt::Display for IngestionError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::RejectedUnpermittedSource(msg) => {
                write!(f, "rejected unpermitted source: {msg}")
            }
            Self::InvalidInput(msg) => write!(f, "invalid ingestion input: {msg}"),
            Self::HttpError(msg) => write!(f, "HTTP API request failed: {msg}"),
            Self::DatabaseError(msg) => write!(f, "database error: {msg}"),
        }
    }
}

impl std::error::Error for IngestionError {}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RawIngestedRecord {
    pub source_kind: SourceKind,
    pub source_url: String,
    pub attribution: String,
    pub is_verified: bool,
    pub destination: String,
    pub province: Option<String>,
    pub place_id_hint: Option<String>,
    pub place_name: String,
    pub place_type_hint: Option<String>,
    pub budget_tier_hint: Option<String>,
    pub est_cost: Option<i64>,
    pub price_min: Option<i64>,
    pub price_max: Option<i64>,
    pub avg_duration_mins: Option<i32>,
    pub lat: f64,
    pub lng: f64,
    pub tags: Vec<String>,
    pub raw_text: String,
    pub highlight_food: Option<String>,
    pub cost_tip: Option<String>,
    pub experience_note: Option<String>,
}

pub type ConnectorFuture<'a> =
    Pin<Box<dyn Future<Output = Result<Vec<RawIngestedRecord>, IngestionError>> + Send + 'a>>;

pub trait PermittedSourceConnector: Send + Sync {
    fn source_kind(&self) -> SourceKind;
    fn connector_name(&self) -> &str;
    fn fetch_records(&self) -> ConnectorFuture<'_>;
}

#[derive(Debug, Deserialize)]
struct CuratedFeedEntry {
    #[serde(default = "default_curated_kind")]
    source_kind: String,
    source_url: String,
    attribution: String,
    #[serde(default)]
    is_verified: bool,
    destination: String,
    #[serde(default)]
    province: Option<String>,
    #[serde(default)]
    place_id_hint: Option<String>,
    place_name: String,
    #[serde(default)]
    place_type_hint: Option<String>,
    #[serde(default)]
    budget_tier_hint: Option<String>,
    #[serde(default)]
    est_cost: Option<i64>,
    #[serde(default)]
    price_min: Option<i64>,
    #[serde(default)]
    price_max: Option<i64>,
    #[serde(default)]
    avg_duration_mins: Option<i32>,
    lat: f64,
    lng: f64,
    #[serde(default)]
    tags: Vec<String>,
    #[serde(default)]
    raw_text: String,
    #[serde(default)]
    highlight_food: Option<String>,
    #[serde(default)]
    cost_tip: Option<String>,
    #[serde(default)]
    experience_note: Option<String>,
}

fn default_curated_kind() -> String {
    "curated_feed".to_string()
}

#[derive(Debug, Clone)]
pub struct CuratedPermittedFeedConnector {
    name: String,
    entries_json: String,
}

impl CuratedPermittedFeedConnector {
    pub fn from_json_str(
        name: impl Into<String>,
        json: impl Into<String>,
    ) -> Result<Self, IngestionError> {
        let entries_json = json.into();
        let trimmed = entries_json.trim_start().to_ascii_lowercase();
        if trimmed.starts_with("<!doctype html") || trimmed.starts_with("<html") {
            return Err(IngestionError::RejectedUnpermittedSource(
                "raw HTML payload is prohibited; only permitted JSON feeds are accepted"
                    .to_string(),
            ));
        }
        serde_json::from_str::<Vec<CuratedFeedEntry>>(&entries_json).map_err(|err| {
            IngestionError::InvalidInput(format!("invalid curated feed JSON: {err}"))
        })?;
        Ok(Self {
            name: name.into(),
            entries_json,
        })
    }

    pub fn from_file(path: &Path) -> Result<Self, IngestionError> {
        let content = std::fs::read_to_string(path).map_err(|err| {
            IngestionError::InvalidInput(format!("failed to read {}: {err}", path.display()))
        })?;
        let name = path
            .file_name()
            .and_then(|s| s.to_str())
            .unwrap_or("curated-feed");
        Self::from_json_str(name, content)
    }
}

impl PermittedSourceConnector for CuratedPermittedFeedConnector {
    fn source_kind(&self) -> SourceKind {
        SourceKind::CuratedPermittedFeed
    }

    fn connector_name(&self) -> &str {
        &self.name
    }

    fn fetch_records(&self) -> ConnectorFuture<'_> {
        Box::pin(async move {
            let entries: Vec<CuratedFeedEntry> = serde_json::from_str(&self.entries_json)
                .map_err(|err| IngestionError::InvalidInput(err.to_string()))?;

            let mut records = Vec::with_capacity(entries.len());
            for entry in entries {
                let source_kind = SourceKind::parse_permitted(&entry.source_kind)?;
                if looks_like_raw_html(&entry.raw_text) {
                    return Err(IngestionError::RejectedUnpermittedSource(
                        "raw HTML content in record body is prohibited".to_string(),
                    ));
                }
                let source_url = canonicalize_source_url(&entry.source_url)?;
                let attribution = entry.attribution.trim().to_string();
                if attribution.is_empty() {
                    return Err(IngestionError::InvalidInput(
                        "attribution must not be empty".to_string(),
                    ));
                }

                records.push(RawIngestedRecord {
                    source_kind,
                    source_url,
                    attribution,
                    is_verified: entry.is_verified,
                    destination: entry.destination,
                    province: entry.province,
                    place_id_hint: entry.place_id_hint,
                    place_name: entry.place_name,
                    place_type_hint: entry.place_type_hint,
                    budget_tier_hint: entry.budget_tier_hint,
                    est_cost: entry.est_cost,
                    price_min: entry.price_min,
                    price_max: entry.price_max,
                    avg_duration_mins: entry.avg_duration_mins,
                    lat: entry.lat,
                    lng: entry.lng,
                    tags: entry.tags,
                    raw_text: entry.raw_text,
                    highlight_food: entry.highlight_food,
                    cost_tip: entry.cost_tip,
                    experience_note: entry.experience_note,
                });
            }

            Ok(records)
        })
    }
}

pub fn looks_like_raw_html(raw: &str) -> bool {
    let lower = raw.trim_start().to_ascii_lowercase();
    lower.starts_with("<!doctype html")
        || lower.starts_with("<html")
        || lower.contains("</html>")
        || lower.contains("</body>")
}

pub fn canonicalize_source_url(raw: &str) -> Result<String, IngestionError> {
    let trimmed = raw.trim().trim_end_matches('/');
    if !(trimmed.starts_with("https://") || trimmed.starts_with("http://")) {
        return Err(IngestionError::InvalidInput(format!(
            "source_url must start with http:// or https://, got '{raw}'"
        )));
    }
    Ok(trimmed.to_string())
}

use sha2::{Digest, Sha256};

use crate::domain::{BudgetTier, PlaceType, clean_review_text, normalize_whitespace};

#[derive(Debug, Clone, PartialEq)]
pub struct NormalizedDestination {
    pub destination_id: String,
    pub name: String,
    pub province: String,
    pub center_lat: f64,
    pub center_lng: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ClassifiedPricing {
    pub budget_tier: BudgetTier,
    /// `None` when no source states a price: unknown prices stay unknown, never invented.
    pub est_cost: Option<i64>,
    pub price_min: Option<i64>,
    pub price_max: Option<i64>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CleanedReviewChunk {
    pub cleaned_text: String,
    pub content_hash: String,
    pub highlight_food: Option<String>,
    pub cost_tip: Option<String>,
    pub experience_note: Option<String>,
}

fn fold_vietnamese_char(ch: char) -> char {
    match ch {
        'à' | 'á' | 'ả' | 'ã' | 'ạ' | 'ă' | 'ằ' | 'ắ' | 'ẳ' | 'ẵ' | 'ặ' | 'â' | 'ầ' | 'ấ' | 'ẩ'
        | 'ẫ' | 'ậ' => 'a',
        'À' | 'Á' | 'Ả' | 'Ã' | 'Ạ' | 'Ă' | 'Ằ' | 'Ắ' | 'Ẳ' | 'Ẵ' | 'Ặ' | 'Â' | 'Ầ' | 'Ấ' | 'Ẩ'
        | 'Ẫ' | 'Ậ' => 'A',
        'đ' => 'd',
        'Đ' => 'D',
        'è' | 'é' | 'ẻ' | 'ẽ' | 'ẹ' | 'ê' | 'ề' | 'ế' | 'ể' | 'ễ' | 'ệ' => 'e',
        'È' | 'É' | 'Ẻ' | 'Ẽ' | 'Ẹ' | 'Ê' | 'Ề' | 'Ế' | 'Ể' | 'Ễ' | 'Ệ' => 'E',
        'ì' | 'í' | 'ỉ' | 'ĩ' | 'ị' => 'i',
        'Ì' | 'Í' | 'Ỉ' | 'Ĩ' | 'Ị' => 'I',
        'ò' | 'ó' | 'ỏ' | 'õ' | 'ọ' | 'ô' | 'ồ' | 'ố' | 'ổ' | 'ỗ' | 'ộ' | 'ơ' | 'ờ' | 'ớ' | 'ở'
        | 'ỡ' | 'ợ' => 'o',
        'Ò' | 'Ó' | 'Ỏ' | 'Õ' | 'Ọ' | 'Ô' | 'Ồ' | 'Ố' | 'Ổ' | 'Ỗ' | 'Ộ' | 'Ơ' | 'Ờ' | 'Ớ' | 'Ở'
        | 'Ỡ' | 'Ợ' => 'O',
        'ù' | 'ú' | 'ủ' | 'ũ' | 'ụ' | 'ư' | 'ừ' | 'ứ' | 'ử' | 'ữ' | 'ự' => 'u',
        'Ù' | 'Ú' | 'Ủ' | 'Ũ' | 'Ụ' | 'Ư' | 'Ừ' | 'Ứ' | 'Ử' | 'Ữ' | 'Ự' => 'U',
        'ỳ' | 'ý' | 'ỷ' | 'ỹ' | 'ỵ' => 'y',
        'Ỳ' | 'Ý' | 'Ỷ' | 'Ỹ' | 'Ỵ' => 'Y',
        other => other,
    }
}

pub fn fold_vietnamese_ascii(raw: &str) -> String {
    normalize_whitespace(raw)
        .chars()
        .map(fold_vietnamese_char)
        .collect()
}

pub fn slugify_kebab(raw: &str) -> String {
    let folded = fold_vietnamese_ascii(raw).to_ascii_lowercase();
    let mut slug = String::with_capacity(folded.len());
    let mut prev_dash = false;
    for ch in folded.chars() {
        if ch.is_ascii_alphanumeric() {
            slug.push(ch);
            prev_dash = false;
        } else if !prev_dash && !slug.is_empty() {
            slug.push('-');
            prev_dash = true;
        }
    }
    slug.trim_end_matches('-').to_string()
}

fn strip_admin_prefix(raw: &str) -> String {
    let cleaned = normalize_whitespace(raw);
    let folded_lower = fold_vietnamese_ascii(&cleaned).to_ascii_lowercase();
    const PREFIXES: &[&str] = &[
        "thanh pho ",
        "tp. ",
        "tp ",
        "tinh ",
        "thi xa ",
        "thi tran ",
        "huyen ",
    ];
    for prefix in PREFIXES {
        if folded_lower.starts_with(prefix) {
            let trimmed: String = cleaned.chars().skip(prefix.chars().count()).collect();
            return trimmed.trim().to_string();
        }
    }
    cleaned
}

fn canonical_vn_destination(
    slug: &str,
) -> Option<(&'static str, &'static str, &'static str, f64, f64)> {
    match slug {
        "da-lat" | "dalat" => Some(("da-lat", "Đà Lạt", "Lâm Đồng", 11.9404, 108.4383)),
        "da-nang" | "danang" => Some(("da-nang", "Đà Nẵng", "Đà Nẵng", 16.0544, 108.2022)),
        "ha-noi" | "hanoi" => Some(("ha-noi", "Hà Nội", "Hà Nội", 21.0278, 105.8342)),
        "ho-chi-minh" | "sai-gon" | "saigon" | "hcm" => Some((
            "ho-chi-minh",
            "TP. Hồ Chí Minh",
            "TP. Hồ Chí Minh",
            10.8231,
            106.6297,
        )),
        "hoi-an" | "hoian" => Some(("hoi-an", "Hội An", "Quảng Nam", 15.8801, 108.3380)),
        "nha-trang" | "nhatrang" => {
            Some(("nha-trang", "Nha Trang", "Khánh Hòa", 12.2388, 109.1967))
        }
        "phu-quoc" | "phuquoc" => Some(("phu-quoc", "Phú Quốc", "Kiên Giang", 10.2899, 103.9840)),
        "hue" | "thua-thien-hue" => Some(("hue", "Huế", "Thừa Thiên Huế", 16.4637, 107.5909)),
        "sa-pa" | "sapa" => Some(("sa-pa", "Sa Pa", "Lào Cai", 22.3364, 103.8438)),
        _ => None,
    }
}

pub fn normalize_destination(
    raw_name: &str,
    raw_province: Option<&str>,
    fallback_lat: f64,
    fallback_lng: f64,
) -> Result<NormalizedDestination, IngestionError> {
    let stripped = strip_admin_prefix(raw_name);
    let slug = slugify_kebab(&stripped);
    if slug.is_empty() {
        return Err(IngestionError::InvalidInput(
            "destination name must not be empty".to_string(),
        ));
    }

    if let Some((canon_id, canon_name, canon_province, lat, lng)) = canonical_vn_destination(&slug)
    {
        let province = raw_province
            .map(normalize_whitespace)
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| canon_province.to_string());
        return Ok(NormalizedDestination {
            destination_id: canon_id.to_string(),
            name: canon_name.to_string(),
            province,
            center_lat: lat,
            center_lng: lng,
        });
    }

    let province = raw_province
        .map(normalize_whitespace)
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| stripped.clone());

    Ok(NormalizedDestination {
        destination_id: slug,
        name: stripped,
        province,
        center_lat: fallback_lat,
        center_lng: fallback_lng,
    })
}

pub fn classify_place_type(
    hint: Option<&str>,
    place_name: &str,
    raw_text: &str,
    tags: &[String],
) -> PlaceType {
    if let Some(raw_hint) = hint {
        let lower_hint = fold_vietnamese_ascii(raw_hint).to_ascii_lowercase();
        if let Some(parsed) = PlaceType::parse(lower_hint.trim()) {
            return parsed;
        }
        if lower_hint.contains("cafe") || lower_hint.contains("coffee") {
            return PlaceType::Cafe;
        }
        if matches!(
            lower_hint.trim(),
            "hotel" | "hostel" | "homestay" | "guest_house" | "resort" | "villa" | "motel"
        ) {
            return PlaceType::Lodging;
        }
        if matches!(
            lower_hint.trim(),
            "restaurant" | "fast_food" | "food_court" | "food" | "street_food"
        ) {
            return PlaceType::Eating;
        }
        if matches!(
            lower_hint.trim(),
            "attraction" | "viewpoint" | "museum" | "park" | "garden" | "waterfall"
        ) {
            return PlaceType::Sightseeing;
        }
    }

    let combined = format!(
        "{} {} {}",
        fold_vietnamese_ascii(place_name),
        tags.iter()
            .map(|t| fold_vietnamese_ascii(t))
            .collect::<Vec<_>>()
            .join(" "),
        fold_vietnamese_ascii(raw_text)
    )
    .to_ascii_lowercase();

    let name_folded = fold_vietnamese_ascii(place_name).to_ascii_lowercase();
    for text in [&name_folded, &combined] {
        if [
            "cafe", "coffee", "ca phe", "tiem tra", "tra sua", "espresso",
        ]
        .iter()
        .any(|kw| text.contains(kw))
        {
            return PlaceType::Cafe;
        }
        if [
            "homestay",
            "hostel",
            "hotel",
            "resort",
            "villa",
            "nha nghi",
            "khach san",
            "luu tru",
        ]
        .iter()
        .any(|kw| text.contains(kw))
        {
            return PlaceType::Lodging;
        }
        if [
            "banh mi",
            "banh can",
            "banh uot",
            "lau ",
            "com nieu",
            "nem nuong",
            "pho ",
            "bun ",
            "quan an",
            "tiem nuong",
            "nha hang",
            "am thuc",
            "restaurant",
            "good_food",
        ]
        .iter()
        .any(|kw| text.contains(kw))
        {
            return PlaceType::Eating;
        }
    }

    PlaceType::Sightseeing
}

fn parse_vnd_tokens(raw_text: &str) -> Vec<i64> {
    let normalized = fold_vietnamese_ascii(raw_text).to_ascii_lowercase();
    if normalized.contains("mien phi") || normalized.contains("free entry") {
        return vec![0];
    }

    let mut amounts = Vec::new();
    let chars: Vec<char> = normalized.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        if chars[i].is_ascii_digit() {
            let start = i;
            while i < chars.len()
                && (chars[i].is_ascii_digit() || chars[i] == '.' || chars[i] == ',')
            {
                i += 1;
            }
            let num_slice: String = chars[start..i].iter().collect();
            let suffix: String = chars[i..chars.len().min(i + 5)].iter().collect();
            let digits_only: String = num_slice.chars().filter(char::is_ascii_digit).collect();
            if let Ok(val) = digits_only.parse::<i64>() {
                if suffix.starts_with('k') {
                    if (1..=50_000).contains(&val) {
                        amounts.push(val * 1_000);
                    }
                } else if num_slice.contains('.') || num_slice.contains(',') {
                    // Thousands groups only ("35.000"), so "14:15,16:30" opening hours are no price.
                    let grouped = num_slice
                        .trim_end_matches(['.', ','])
                        .split(['.', ','])
                        .skip(1)
                        .all(|group| group.len() == 3);
                    if grouped && (1_000..=50_000_000).contains(&val) {
                        amounts.push(val);
                    }
                } else if (10_000..=50_000_000).contains(&val)
                    && (suffix.contains("vnd") || suffix.contains("d"))
                {
                    amounts.push(val);
                }
            }
        } else {
            i += 1;
        }
    }
    amounts
}

pub fn classify_budget_tier(
    place_type: PlaceType,
    tier_hint: Option<&str>,
    est_cost: Option<i64>,
    price_min: Option<i64>,
    price_max: Option<i64>,
    raw_text: &str,
) -> ClassifiedPricing {
    let text_amounts = parse_vnd_tokens(raw_text);
    let parsed_min = text_amounts.iter().copied().min();
    let parsed_max = text_amounts.iter().copied().max();

    let mut p_min = price_min.or(parsed_min).or(est_cost).map(|v| v.max(0));
    let mut p_max = price_max
        .or(parsed_max)
        .or(est_cost)
        .or(p_min)
        .map(|v| v.max(p_min.unwrap_or(0)));
    let est = est_cost
        .or_else(|| Some((p_min? + p_max?) / 2))
        .map(|v| v.max(0));
    if let Some(est) = est.filter(|&e| e > 0)
        && p_min == Some(0)
        && p_max == Some(0)
    {
        p_min = Some(est);
        p_max = Some(est);
    }

    let parsed_hint =
        tier_hint.and_then(|h| BudgetTier::parse(h.trim().to_ascii_lowercase().as_str()));
    // Unknown price and no hint: the neutral middle tier, so no BudgetMode excludes it.
    let budget_tier = parsed_hint.unwrap_or(match (place_type, est) {
        (_, None) => BudgetTier::Moderate,
        (PlaceType::Lodging, Some(est)) => {
            if est <= 400_000 {
                BudgetTier::Saving
            } else if est <= 1_000_000 {
                BudgetTier::Moderate
            } else {
                BudgetTier::Comfort
            }
        }
        (PlaceType::Eating | PlaceType::Cafe | PlaceType::Sightseeing, Some(est)) => {
            if est <= 70_000 {
                BudgetTier::Saving
            } else if est <= 200_000 {
                BudgetTier::Moderate
            } else {
                BudgetTier::Comfort
            }
        }
    });

    ClassifiedPricing {
        budget_tier,
        est_cost: est,
        price_min: p_min,
        price_max: p_max,
    }
}

pub fn compute_content_hash(cleaned_text: &str) -> String {
    let mut hasher = Sha256::new();
    hasher.update(cleaned_text.trim().to_lowercase().as_bytes());
    hex::encode(hasher.finalize())
}

fn clean_optional_field(raw: Option<&str>) -> Option<String> {
    raw.map(clean_review_text).filter(|s| !s.is_empty())
}

fn split_sentences(cleaned_text: &str) -> Vec<String> {
    let chars: Vec<char> = cleaned_text.chars().collect();
    let mut sentences = Vec::new();
    let mut start = 0;

    for (idx, &ch) in chars.iter().enumerate() {
        let is_decimal_or_thousands_dot = ch == '.'
            && idx > 0
            && idx + 1 < chars.len()
            && chars[idx - 1].is_ascii_digit()
            && chars[idx + 1].is_ascii_digit();

        if matches!(ch, '.' | '!' | '?' | ';' | '\n') && !is_decimal_or_thousands_dot {
            let segment: String = chars[start..idx].iter().collect();
            let trimmed = segment.trim();
            if !trimmed.is_empty() {
                sentences.push(trimmed.to_string());
            }
            start = idx + 1;
        }
    }

    if start < chars.len() {
        let segment: String = chars[start..].iter().collect();
        let trimmed = segment.trim();
        if !trimmed.is_empty() {
            sentences.push(trimmed.to_string());
        }
    }

    sentences
}

pub fn clean_and_extract_chunk(
    raw_text: &str,
    place_type: PlaceType,
    highlight_food_hint: Option<&str>,
    cost_tip_hint: Option<&str>,
    experience_note_hint: Option<&str>,
) -> CleanedReviewChunk {
    let cleaned_text = clean_review_text(raw_text);
    let content_hash = compute_content_hash(&cleaned_text);

    let sentences = split_sentences(&cleaned_text);

    let cost_tip = clean_optional_field(cost_tip_hint).or_else(|| {
        sentences
            .iter()
            .find(|s| {
                let f = fold_vietnamese_ascii(s).to_ascii_lowercase();
                f.contains("vnd")
                    || f.contains("gia ")
                    || f.contains("khoang ")
                    || f.contains("mien phi")
                    || f.contains("ve ")
                    || !parse_vnd_tokens(s).is_empty()
            })
            .cloned()
    });

    let highlight_food = clean_optional_field(highlight_food_hint).or_else(|| {
        if !matches!(place_type, PlaceType::Eating | PlaceType::Cafe) {
            return None;
        }
        sentences
            .iter()
            .find(|s| {
                let f = fold_vietnamese_ascii(s).to_ascii_lowercase();
                [
                    "mon",
                    "nen goi",
                    "banh",
                    "lau",
                    "pho",
                    "bun",
                    "com",
                    "nuong",
                    "ca phe",
                    "tra ",
                    "nuoc cham",
                    "sua dau nanh",
                ]
                .iter()
                .any(|kw| f.contains(kw))
            })
            .cloned()
    });

    let experience_note = clean_optional_field(experience_note_hint).or_else(|| {
        sentences
            .iter()
            .find(|s| {
                if cost_tip.as_deref() == Some(s.as_str())
                    || highlight_food.as_deref() == Some(s.as_str())
                {
                    return false;
                }
                let f = fold_vietnamese_ascii(s).to_ascii_lowercase();
                [
                    "buoi sang",
                    "buoi chieu",
                    "buoi toi",
                    "truoc ",
                    "dong",
                    "yen tinh",
                    "khong gian",
                    "thoang",
                    "ngoi",
                    "view",
                    "sach",
                    "gui xe",
                    "dat ban",
                ]
                .iter()
                .any(|kw| f.contains(kw))
            })
            .cloned()
    });

    CleanedReviewChunk {
        cleaned_text,
        content_hash,
        highlight_food,
        cost_tip,
        experience_note,
    }
}

use std::collections::HashMap;
use std::time::Duration;

pub const DEFAULT_YOUTUBE_API_BASE_URL: &str = "https://www.googleapis.com/youtube/v3";
pub const DEFAULT_OVERPASS_API_URL: &str = "https://overpass-api.de/api/interpreter";
pub const ODBL_ATTRIBUTION: &str =
    "© OpenStreetMap contributors (https://www.openstreetmap.org/copyright)";

fn build_http_client(user_agent: Option<&str>) -> Result<reqwest::Client, IngestionError> {
    crate::llm::build_http_client(Duration::from_secs(15), user_agent)
        .map_err(|err| IngestionError::HttpError(err.to_string()))
}

async fn read_permitted_json_response(
    response: reqwest::Response,
) -> Result<String, IngestionError> {
    let status = response.status();
    let content_type = response
        .headers()
        .get(reqwest::header::CONTENT_TYPE)
        .and_then(|v| v.to_str().ok())
        .unwrap_or("")
        .to_ascii_lowercase();
    let body = response
        .text()
        .await
        .map_err(|err| IngestionError::HttpError(err.to_string()))?;

    if content_type.contains("text/html") || looks_like_raw_html(&body) {
        return Err(IngestionError::RejectedUnpermittedSource(
            "HTTP endpoint returned HTML instead of an official JSON API payload".to_string(),
        ));
    }

    if !status.is_success() {
        return Err(IngestionError::HttpError(format!(
            "API returned HTTP {status}: {body}"
        )));
    }

    Ok(body)
}

fn extract_place_name_from_video_title(title: &str) -> String {
    let cleaned = clean_review_text(title);
    for separator in [" - ", " | ", " – ", ": "] {
        if let Some((head, _)) = cleaned.split_once(separator) {
            let trimmed = head.trim();
            if trimmed.chars().count() >= 3 {
                return trimmed.to_string();
            }
        }
    }
    cleaned
}

#[derive(Debug, Deserialize)]
struct YouTubeSearchResponse {
    #[serde(default)]
    items: Vec<YouTubeSearchItem>,
}

#[derive(Debug, Deserialize)]
#[serde(untagged)]
enum YouTubeItemId {
    SearchObject {
        #[serde(rename = "videoId")]
        video_id: Option<String>,
    },
    DirectString(String),
}

impl YouTubeItemId {
    fn into_video_id(self) -> Option<String> {
        match self {
            Self::SearchObject { video_id } => video_id,
            Self::DirectString(id) => Some(id),
        }
    }
}

#[derive(Debug, Deserialize)]
struct YouTubeSearchItem {
    id: YouTubeItemId,
    snippet: YouTubeSnippet,
}

#[derive(Debug, Deserialize)]
struct YouTubeSnippet {
    title: String,
    #[serde(default)]
    description: String,
    #[serde(rename = "channelTitle", default)]
    channel_title: String,
}

#[derive(Debug, Clone)]
pub struct YouTubeDataApiConnector {
    name: String,
    base_url: String,
    api_key: String,
    query: String,
    destination: String,
    province: Option<String>,
    default_lat: f64,
    default_lng: f64,
    max_results: u8,
}

impl YouTubeDataApiConnector {
    pub fn new(
        base_url: impl Into<String>,
        api_key: impl Into<String>,
        query: impl Into<String>,
        destination: impl Into<String>,
        province: Option<String>,
        default_lat: f64,
        default_lng: f64,
    ) -> Self {
        Self {
            name: "youtube-data-api-v3".to_string(),
            base_url: base_url.into().trim_end_matches('/').to_string(),
            api_key: api_key.into(),
            query: query.into(),
            destination: destination.into(),
            province,
            default_lat,
            default_lng,
            max_results: 10,
        }
    }

    pub fn official(
        api_key: impl Into<String>,
        query: impl Into<String>,
        destination: impl Into<String>,
        province: Option<String>,
        default_lat: f64,
        default_lng: f64,
    ) -> Self {
        Self::new(
            DEFAULT_YOUTUBE_API_BASE_URL,
            api_key,
            query,
            destination,
            province,
            default_lat,
            default_lng,
        )
    }
}

impl PermittedSourceConnector for YouTubeDataApiConnector {
    fn source_kind(&self) -> SourceKind {
        SourceKind::YouTubeDataApiV3
    }

    fn connector_name(&self) -> &str {
        &self.name
    }

    fn fetch_records(&self) -> ConnectorFuture<'_> {
        Box::pin(async move {
            if self.api_key.trim().is_empty() {
                return Err(IngestionError::InvalidInput(
                    "YouTube Data API v3 requires a non-empty API key".to_string(),
                ));
            }
            let client = build_http_client(Some("TravelAppIngestionWorker/0.1"))?;
            let url = format!("{}/search", self.base_url);
            let response = client
                .get(&url)
                .query(&[
                    ("part", "snippet"),
                    ("type", "video"),
                    ("q", self.query.as_str()),
                    ("maxResults", &self.max_results.to_string()),
                    ("key", self.api_key.as_str()),
                ])
                .send()
                .await
                .map_err(|err| IngestionError::HttpError(err.to_string()))?;

            let body = read_permitted_json_response(response).await?;
            let parsed: YouTubeSearchResponse = serde_json::from_str(&body).map_err(|err| {
                IngestionError::InvalidInput(format!("invalid YouTube API JSON: {err}"))
            })?;

            let mut records = Vec::new();
            for item in parsed.items {
                let Some(video_id) = item.id.into_video_id() else {
                    continue;
                };
                let video_id = video_id.trim();
                if video_id.is_empty() {
                    continue;
                }
                let channel = normalize_whitespace(&item.snippet.channel_title);
                if channel.is_empty() {
                    continue;
                }
                let place_name = extract_place_name_from_video_title(&item.snippet.title);
                if place_name.is_empty() {
                    continue;
                }
                let raw_text = if item.snippet.description.trim().is_empty() {
                    item.snippet.title.clone()
                } else {
                    item.snippet.description
                };

                records.push(RawIngestedRecord {
                    source_kind: SourceKind::YouTubeDataApiV3,
                    source_url: format!("https://www.youtube.com/watch?v={video_id}"),
                    attribution: format!("{channel} (YouTube)"),
                    is_verified: true,
                    destination: self.destination.clone(),
                    province: self.province.clone(),
                    place_id_hint: None,
                    place_name,
                    place_type_hint: None,
                    budget_tier_hint: None,
                    est_cost: None,
                    price_min: None,
                    price_max: None,
                    avg_duration_mins: None,
                    lat: self.default_lat,
                    lng: self.default_lng,
                    tags: Vec::new(),
                    raw_text,
                    highlight_food: None,
                    cost_tip: None,
                    experience_note: None,
                });
            }

            Ok(records)
        })
    }
}

#[derive(Debug, Deserialize)]
struct OverpassResponse {
    #[serde(default)]
    elements: Vec<OverpassElement>,
}

#[derive(Debug, Deserialize)]
struct OverpassElement {
    #[serde(rename = "type")]
    element_type: String,
    id: i64,
    lat: Option<f64>,
    lon: Option<f64>,
    center: Option<OverpassCenter>,
    #[serde(default)]
    tags: HashMap<String, String>,
}

#[derive(Debug, Deserialize)]
struct OverpassCenter {
    lat: f64,
    lon: f64,
}

/// `BudgetTier` for OSM lodging from its kind and star rating, since OSM rarely carries prices.
fn osm_lodging_tier(tags: &HashMap<String, String>) -> Option<&'static str> {
    let stars = tags
        .get("stars")
        .and_then(|s| s.trim_end_matches('S').parse::<f32>().ok());
    match tags.get("tourism")?.as_str() {
        "hostel" | "guest_house" | "motel" | "camp_site" => Some("saving"),
        "resort" => Some("comfort"),
        "hotel" if stars.is_some_and(|s| s >= 4.0) => Some("comfort"),
        "hotel" | "apartment" | "chalet" => Some("moderate"),
        _ => None,
    }
}

#[derive(Debug, Clone)]
pub struct OsmOverpassConnector {
    name: String,
    base_url: String,
    user_agent: String,
    destination: String,
    province: Option<String>,
    overpass_ql: String,
}

impl OsmOverpassConnector {
    pub fn new(
        base_url: impl Into<String>,
        user_agent: impl Into<String>,
        destination: impl Into<String>,
        province: Option<String>,
        overpass_ql: impl Into<String>,
    ) -> Self {
        Self {
            name: "osm-overpass".to_string(),
            base_url: base_url.into(),
            user_agent: user_agent.into(),
            destination: destination.into(),
            province,
            overpass_ql: overpass_ql.into(),
        }
    }

    pub fn official(
        user_agent: impl Into<String>,
        destination: impl Into<String>,
        province: Option<String>,
        overpass_ql: impl Into<String>,
    ) -> Self {
        Self::new(
            DEFAULT_OVERPASS_API_URL,
            user_agent,
            destination,
            province,
            overpass_ql,
        )
    }
}

impl PermittedSourceConnector for OsmOverpassConnector {
    fn source_kind(&self) -> SourceKind {
        SourceKind::OsmOverpass
    }

    fn connector_name(&self) -> &str {
        &self.name
    }

    fn fetch_records(&self) -> ConnectorFuture<'_> {
        Box::pin(async move {
            if self.user_agent.trim().is_empty() {
                return Err(IngestionError::InvalidInput(
                    "OSM Overpass requires a custom User-Agent per usage policy".to_string(),
                ));
            }
            let client = build_http_client(Some(self.user_agent.trim()))?;
            let response = client
                .post(&self.base_url)
                .form(&[("data", self.overpass_ql.as_str())])
                .send()
                .await
                .map_err(|err| IngestionError::HttpError(err.to_string()))?;

            let body = read_permitted_json_response(response).await?;
            let parsed: OverpassResponse = serde_json::from_str(&body).map_err(|err| {
                IngestionError::InvalidInput(format!("invalid Overpass JSON: {err}"))
            })?;

            let mut records = Vec::new();
            for elem in parsed.elements {
                let Some(place_name) = elem
                    .tags
                    .get("name")
                    .map(|n| normalize_whitespace(n))
                    .filter(|n| !n.is_empty())
                else {
                    continue;
                };
                let (lat, lng) = match (elem.lat, elem.lon, elem.center) {
                    (Some(lat), Some(lon), _) => (lat, lon),
                    (_, _, Some(center)) => (center.lat, center.lon),
                    _ => continue,
                };
                let place_type_hint = elem
                    .tags
                    .get("amenity")
                    .or_else(|| elem.tags.get("tourism"))
                    .cloned();

                let mut tags = Vec::new();
                if let Some(cuisine) = elem.tags.get("cuisine") {
                    tags.push(cuisine.clone());
                }
                // fee=no is a free entrance, not a free meal.
                let sells_food = elem.tags.get("amenity").is_some_and(|a| {
                    matches!(a.as_str(), "restaurant" | "fast_food" | "cafe" | "bar")
                });
                let fee_free = !sells_food && elem.tags.get("fee").is_some_and(|f| f == "no");
                let raw_text = if fee_free {
                    format!("{place_name} miễn phí vé vào cổng theo dữ liệu OpenStreetMap.")
                } else if let Some(hours) = elem.tags.get("opening_hours") {
                    format!("{place_name} mở cửa tham khảo {hours}.")
                } else {
                    format!("{place_name} được ghi nhận từ bản đồ mở OpenStreetMap.")
                };

                records.push(RawIngestedRecord {
                    source_kind: SourceKind::OsmOverpass,
                    source_url: format!(
                        "https://www.openstreetmap.org/{}/{}",
                        elem.element_type, elem.id
                    ),
                    attribution: ODBL_ATTRIBUTION.to_string(),
                    is_verified: true,
                    destination: self.destination.clone(),
                    province: self.province.clone(),
                    place_id_hint: Some(format!("osm-{}-{}", elem.element_type, elem.id)),
                    place_name,
                    budget_tier_hint: osm_lodging_tier(&elem.tags).map(str::to_string),
                    place_type_hint,
                    est_cost: if fee_free { Some(0) } else { None },
                    price_min: if fee_free { Some(0) } else { None },
                    price_max: if fee_free { Some(0) } else { None },
                    avg_duration_mins: None,
                    lat,
                    lng,
                    tags,
                    raw_text,
                    highlight_food: None,
                    cost_tip: if fee_free {
                        Some("Miễn phí vé vào cổng theo thông tin OpenStreetMap.".to_string())
                    } else {
                        None
                    },
                    experience_note: elem
                        .tags
                        .get("opening_hours")
                        .map(|h| format!("Giờ mở cửa tham khảo: {h}.")),
                });
            }

            Ok(records)
        })
    }
}

use sqlx::{PgPool, Postgres, Row, Transaction};

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct IngestionReport {
    pub fetched_records: usize,
    pub destinations_upserted: usize,
    pub places_inserted: usize,
    pub places_deduplicated: usize,
    pub reviews_upserted: usize,
    pub chunks_inserted: usize,
    pub chunks_deduplicated: usize,
}

fn default_duration_mins(place_type: PlaceType) -> i32 {
    match place_type {
        PlaceType::Eating => 45,
        PlaceType::Cafe => 60,
        PlaceType::Sightseeing => 75,
        PlaceType::Lodging => 480,
    }
}

fn tokens_similar(a_slug: &str, b_slug: &str) -> bool {
    if a_slug == b_slug || a_slug.contains(b_slug) || b_slug.contains(a_slug) {
        return true;
    }
    let a_tokens: Vec<&str> = a_slug.split('-').filter(|t| !t.is_empty()).collect();
    let b_tokens: Vec<&str> = b_slug.split('-').filter(|t| !t.is_empty()).collect();
    if a_tokens.is_empty() || b_tokens.is_empty() {
        return false;
    }
    let shared = a_tokens.iter().filter(|t| b_tokens.contains(t)).count();
    let min_len = a_tokens.len().min(b_tokens.len());
    shared * 10 >= min_len * 6
}

async fn find_matching_place_id(
    tx: &mut Transaction<'_, Postgres>,
    destination_id: &str,
    place_id_hint: Option<&str>,
    place_name: &str,
    place_type: PlaceType,
    lat: f64,
    lng: f64,
) -> Result<Option<String>, IngestionError> {
    if let Some(hint) = place_id_hint.map(slugify_kebab).filter(|s| !s.is_empty()) {
        let by_id: Option<String> = sqlx::query_scalar(
            "SELECT place_id FROM places WHERE destination_id = $1 AND place_id = $2",
        )
        .bind(destination_id)
        .bind(&hint)
        .fetch_optional(&mut **tx)
        .await
        .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;
        if by_id.is_some() {
            return Ok(by_id);
        }
    }

    let incoming_slug = slugify_kebab(place_name);
    // OSM records carry exact coordinates, so a shared generic name ("Bánh Tráng Nướng") far away is another Place.
    let has_osm_identity = place_id_hint.is_some_and(|h| h.starts_with("osm-"));
    let rows = sqlx::query(
        "SELECT place_id, name, place_type, \
         ST_DWithin(coords, ST_SetSRID(ST_MakePoint($2, $3), 4326)::geography, 120.0) AS is_nearby \
         FROM places WHERE destination_id = $1 AND NOT is_sample ORDER BY place_id ASC",
    )
    .bind(destination_id)
    .bind(lng)
    .bind(lat)
    .fetch_all(&mut **tx)
    .await
    .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;

    let expected_type = place_type.as_wire();
    for row in rows {
        let existing_id: String = row.get("place_id");
        let existing_name: String = row.get("name");
        let existing_type: String = row.get("place_type");
        let is_nearby: bool = row.get("is_nearby");
        let existing_slug = slugify_kebab(&existing_name);

        if (existing_slug == incoming_slug && (is_nearby || !has_osm_identity))
            || (is_nearby
                && existing_type == expected_type
                && tokens_similar(&existing_slug, &incoming_slug))
        {
            return Ok(Some(existing_id));
        }
    }

    Ok(None)
}

/// The stored `Destination` (name, province, centre) for a destination id or name.
pub async fn load_destination(
    pool: &PgPool,
    raw_name: &str,
) -> Result<NormalizedDestination, IngestionError> {
    let id = normalize_destination(raw_name, None, 0.0, 0.0)?.destination_id;
    let row: Option<(String, String, String, f64, f64)> = sqlx::query_as(
        "SELECT destination_id, name, province, ST_Y(center::geometry), ST_X(center::geometry) \
         FROM destinations WHERE destination_id = $1",
    )
    .bind(&id)
    .fetch_optional(pool)
    .await
    .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;
    let (destination_id, name, province, center_lat, center_lng) = row
        .ok_or_else(|| IngestionError::InvalidInput(format!("unknown destination '{raw_name}'")))?;
    Ok(NormalizedDestination {
        destination_id,
        name,
        province,
        center_lat,
        center_lng,
    })
}

pub async fn ingest_from_connector(
    pool: &PgPool,
    connector: &dyn PermittedSourceConnector,
) -> Result<IngestionReport, IngestionError> {
    let raw_records = connector.fetch_records().await?;
    ingest_records(pool, raw_records).await
}

pub async fn ingest_records(
    pool: &PgPool,
    raw_records: Vec<RawIngestedRecord>,
) -> Result<IngestionReport, IngestionError> {
    let mut report = IngestionReport {
        fetched_records: raw_records.len(),
        ..IngestionReport::default()
    };

    let mut tx = pool
        .begin()
        .await
        .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;

    for raw in raw_records {
        if looks_like_raw_html(&raw.raw_text) {
            return Err(IngestionError::RejectedUnpermittedSource(
                "raw HTML content in record body is prohibited".to_string(),
            ));
        }
        if !(raw.lat.is_finite()
            && raw.lng.is_finite()
            && (-90.0..=90.0).contains(&raw.lat)
            && (-180.0..=180.0).contains(&raw.lng))
        {
            return Err(IngestionError::InvalidInput(format!(
                "invalid coordinates ({}, {}) for '{}'",
                raw.lat, raw.lng, raw.place_name
            )));
        }

        let source_url = canonicalize_source_url(&raw.source_url)?;
        let attribution = normalize_whitespace(&raw.attribution);
        if attribution.is_empty() {
            return Err(IngestionError::InvalidInput(
                "attribution must not be empty".to_string(),
            ));
        }
        let place_name = normalize_whitespace(&raw.place_name);
        if place_name.is_empty() {
            return Err(IngestionError::InvalidInput(
                "place_name must not be empty".to_string(),
            ));
        }

        let dest =
            normalize_destination(&raw.destination, raw.province.as_deref(), raw.lat, raw.lng)?;

        let dest_res = sqlx::query(
            "INSERT INTO destinations (destination_id, name, province, center) \
             VALUES ($1, $2, $3, ST_SetSRID(ST_MakePoint($4, $5), 4326)::geography) \
             ON CONFLICT (destination_id) DO NOTHING",
        )
        .bind(&dest.destination_id)
        .bind(&dest.name)
        .bind(&dest.province)
        .bind(dest.center_lng)
        .bind(dest.center_lat)
        .execute(&mut *tx)
        .await
        .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;
        if dest_res.rows_affected() > 0 {
            report.destinations_upserted += 1;
        }

        let place_type = classify_place_type(
            raw.place_type_hint.as_deref(),
            &place_name,
            &raw.raw_text,
            &raw.tags,
        );
        let pricing = classify_budget_tier(
            place_type,
            raw.budget_tier_hint.as_deref(),
            raw.est_cost,
            raw.price_min,
            raw.price_max,
            &raw.raw_text,
        );
        let stated_duration = raw.avg_duration_mins.filter(|&mins| mins > 0);
        let duration_is_estimate = stated_duration.is_none();
        let avg_duration_mins =
            stated_duration.unwrap_or_else(|| default_duration_mins(place_type));
        let clean_tags: Vec<String> = raw
            .tags
            .iter()
            .map(|t| normalize_whitespace(t))
            .filter(|t| !t.is_empty())
            .collect();

        let place_id = if let Some(existing_id) = find_matching_place_id(
            &mut tx,
            &dest.destination_id,
            raw.place_id_hint.as_deref(),
            &place_name,
            place_type,
            raw.lat,
            raw.lng,
        )
        .await?
        {
            if !clean_tags.is_empty() {
                sqlx::query(
                    "UPDATE places \
                     SET tags = ARRAY(SELECT DISTINCT tag FROM unnest(places.tags || $2::TEXT[]) AS tag ORDER BY tag) \
                     WHERE place_id = $1",
                )
                .bind(&existing_id)
                .bind(&clean_tags)
                .execute(&mut *tx)
                .await
                .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;
            }
            report.places_deduplicated += 1;
            existing_id
        } else {
            let candidate_id = raw
                .place_id_hint
                .as_deref()
                .map(slugify_kebab)
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| {
                    format!("{}-{}", dest.destination_id, slugify_kebab(&place_name))
                });

            sqlx::query(
                "INSERT INTO places ( \
                     place_id, destination_id, name, place_type, budget_tier, \
                     est_cost, price_min, price_max, avg_duration_mins, coords, tags, \
                     duration_is_estimate \
                 ) VALUES ( \
                     $1, $2, $3, $4, $5, $6, $7, $8, $9, \
                     ST_SetSRID(ST_MakePoint($10, $11), 4326)::geography, $12, $13 \
                 )",
            )
            .bind(&candidate_id)
            .bind(&dest.destination_id)
            .bind(&place_name)
            .bind(place_type.as_wire())
            .bind(pricing.budget_tier.as_wire())
            .bind(pricing.est_cost)
            .bind(pricing.price_min)
            .bind(pricing.price_max)
            .bind(avg_duration_mins)
            .bind(raw.lng)
            .bind(raw.lat)
            .bind(&clean_tags)
            .bind(duration_is_estimate)
            .execute(&mut *tx)
            .await
            .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;

            report.places_inserted += 1;
            candidate_id
        };

        let chunk = clean_and_extract_chunk(
            &raw.raw_text,
            place_type,
            raw.highlight_food.as_deref(),
            raw.cost_tip.as_deref(),
            raw.experience_note.as_deref(),
        );

        if !chunk.cleaned_text.is_empty() {
            let review_hash = compute_content_hash(&format!("{place_id}|{source_url}"));
            let generated_review_id = format!("rev-{}", &review_hash[..16]);
            let review_id: String = sqlx::query_scalar(
                "INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified) \
                 VALUES ($1, $2, $3, $4, $5) \
                 ON CONFLICT (place_id, source_url) DO UPDATE \
                 SET attribution = EXCLUDED.attribution, \
                     is_verified = reviews.is_verified OR EXCLUDED.is_verified \
                 RETURNING review_id",
            )
            .bind(&generated_review_id)
            .bind(&place_id)
            .bind(&source_url)
            .bind(&attribution)
            .bind(raw.is_verified)
            .fetch_one(&mut *tx)
            .await
            .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;
            report.reviews_upserted += 1;

            let chunk_key = compute_content_hash(&format!("{place_id}|{}", chunk.content_hash));
            let chunk_id = format!("chk-{}", &chunk_key[..16]);
            let next_index: i32 = sqlx::query_scalar(
                "SELECT COALESCE(MAX(chunk_index) + 1, 0) FROM review_chunks WHERE place_id = $1",
            )
            .bind(&place_id)
            .fetch_one(&mut *tx)
            .await
            .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;

            let chunk_res = sqlx::query(
                "INSERT INTO review_chunks ( \
                     chunk_id, review_id, place_id, chunk_index, cleaned_text, content_hash, \
                     highlight_food, cost_tip, experience_note, is_verified \
                 ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) \
                 ON CONFLICT (place_id, content_hash) DO NOTHING",
            )
            .bind(&chunk_id)
            .bind(&review_id)
            .bind(&place_id)
            .bind(next_index)
            .bind(&chunk.cleaned_text)
            .bind(&chunk.content_hash)
            .bind(&chunk.highlight_food)
            .bind(&chunk.cost_tip)
            .bind(&chunk.experience_note)
            .bind(raw.is_verified)
            .execute(&mut *tx)
            .await
            .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;

            if chunk_res.rows_affected() > 0 {
                report.chunks_inserted += 1;
            } else {
                report.chunks_deduplicated += 1;
            }
        }
    }

    tx.commit()
        .await
        .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;

    Ok(report)
}

pub const DEFAULT_TIKTOK_OEMBED_URL: &str = "https://www.tiktok.com/oembed";

/// One curated TikTok link for a `Place`, with an optional TravelApp note (ADR-0006).
#[derive(Debug, Deserialize)]
struct CuratedTikTokEntry {
    place_id: String,
    url: String,
    #[serde(default)]
    curator_note: Option<String>,
}

// Older oEmbed responses carry author/title/thumbnail; the current doc only guarantees embed_product_id.
#[derive(Debug, Deserialize)]
struct TikTokOEmbed {
    #[serde(default)]
    embed_product_id: Option<String>,
    #[serde(default)]
    author_unique_id: Option<String>,
    #[serde(default)]
    title: Option<String>,
    #[serde(default)]
    thumbnail_url: Option<String>,
}

#[derive(Debug, Default, PartialEq, Eq)]
pub struct TikTokIngestionReport {
    pub reviews_upserted: usize,
    pub reviews_unchanged: usize,
    /// (link, reason) for every entry that was not stored.
    pub skipped: Vec<(String, String)>,
}

/// Returns the canonical `https://www.tiktok.com/@handle/video/<id>` link, its handle and video id.
fn parse_tiktok_video_url(raw: &str) -> Option<(String, String, String)> {
    let url = reqwest::Url::parse(raw.trim()).ok()?;
    if url.scheme() != "https" || !matches!(url.host_str()?, "www.tiktok.com" | "tiktok.com") {
        return None;
    }
    let segments: Vec<&str> = url.path_segments()?.filter(|s| !s.is_empty()).collect();
    let [handle, "video", id] = segments.as_slice() else {
        return None;
    };
    let handle = handle.strip_prefix('@').filter(|h| !h.is_empty())?;
    if id.is_empty() || !id.chars().all(|c| c.is_ascii_digit()) {
        return None;
    }
    Some((
        format!("https://www.tiktok.com/@{handle}/video/{id}"),
        handle.to_string(),
        id.to_string(),
    ))
}

async fn fetch_tiktok_oembed(
    client: &reqwest::Client,
    oembed_url: &str,
    video_url: &str,
) -> Result<TikTokOEmbed, IngestionError> {
    let response = client
        .get(oembed_url)
        .query(&[("url", video_url)])
        .send()
        .await
        .map_err(|err| IngestionError::HttpError(err.to_string()))?;
    let body = read_permitted_json_response(response).await?;
    serde_json::from_str(&body)
        .map_err(|err| IngestionError::InvalidInput(format!("invalid oEmbed JSON: {err}")))
}

fn non_empty(raw: Option<&str>) -> Option<String> {
    raw.map(normalize_whitespace).filter(|s| !s.is_empty())
}

/// Resolves each curated TikTok link through oEmbed and upserts it as a real (non-sample) `Review`.
/// oEmbed answers 200 even for made-up ids, so rows stay unverified; the curated feed is the human check.
/// Bad links and failed lookups are skipped and reported; unchanged rows are left untouched.
pub async fn ingest_curated_tiktok_feed(
    pool: &PgPool,
    feed_json: &str,
    oembed_url: &str,
) -> Result<TikTokIngestionReport, IngestionError> {
    let entries: Vec<CuratedTikTokEntry> = serde_json::from_str(feed_json).map_err(|err| {
        IngestionError::InvalidInput(format!("invalid curated TikTok feed JSON: {err}"))
    })?;
    let client = build_http_client(Some("TravelAppIngestionWorker/0.1"))?;
    let mut report = TikTokIngestionReport::default();

    for entry in entries {
        let place_id = entry.place_id.trim();
        let Some((source_url, url_handle, url_video_id)) = parse_tiktok_video_url(&entry.url)
        else {
            report
                .skipped
                .push((entry.url, "not a public TikTok video link".to_string()));
            continue;
        };
        let oembed = match fetch_tiktok_oembed(&client, oembed_url, &source_url).await {
            Ok(oembed) => oembed,
            Err(err) => {
                report
                    .skipped
                    .push((entry.url, format!("oEmbed lookup failed: {err}")));
                continue;
            }
        };
        let embed_id = non_empty(oembed.embed_product_id.as_deref()).unwrap_or(url_video_id);
        let handle = non_empty(oembed.author_unique_id.as_deref()).unwrap_or(url_handle);
        let review_id = format!(
            "rev-tt-{}",
            &compute_content_hash(&format!("{place_id}|{source_url}"))[..16]
        );

        let changed = sqlx::query(
            "INSERT INTO reviews (review_id, place_id, source_url, attribution, is_verified, is_sample, \
                 embed_id, thumbnail_url, caption, curator_note) \
             SELECT $1, $2, $3, $4, FALSE, FALSE, $5, $6, $7, $8 \
             WHERE EXISTS (SELECT 1 FROM places WHERE place_id = $2) \
             ON CONFLICT (place_id, source_url) DO UPDATE \
             SET attribution = EXCLUDED.attribution, is_verified = FALSE, is_sample = FALSE, \
                 embed_id = EXCLUDED.embed_id, thumbnail_url = EXCLUDED.thumbnail_url, \
                 caption = EXCLUDED.caption, curator_note = EXCLUDED.curator_note \
             WHERE (reviews.attribution, reviews.is_verified, reviews.is_sample, reviews.embed_id, \
                    reviews.thumbnail_url, reviews.caption, reviews.curator_note) \
                IS DISTINCT FROM (EXCLUDED.attribution, FALSE, FALSE, EXCLUDED.embed_id, \
                    EXCLUDED.thumbnail_url, EXCLUDED.caption, EXCLUDED.curator_note)",
        )
        .bind(&review_id)
        .bind(place_id)
        .bind(&source_url)
        .bind(format!("@{handle} (TikTok)"))
        .bind(&embed_id)
        .bind(non_empty(oembed.thumbnail_url.as_deref()))
        .bind(non_empty(oembed.title.as_deref()))
        .bind(non_empty(entry.curator_note.as_deref()))
        .execute(pool)
        .await
        .map_err(|err| IngestionError::DatabaseError(err.to_string()))?
        .rows_affected()
            > 0;

        if changed {
            report.reviews_upserted += 1;
            continue;
        }
        let exists: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM reviews WHERE place_id = $1 AND source_url = $2)",
        )
        .bind(place_id)
        .bind(&source_url)
        .fetch_one(pool)
        .await
        .map_err(|err| IngestionError::DatabaseError(err.to_string()))?;
        if exists {
            report.reviews_unchanged += 1;
        } else {
            let reason = format!("unknown place_id '{place_id}'");
            report.skipped.push((entry.url, reason));
        }
    }

    Ok(report)
}

#[cfg(test)]
mod tiktok_url_tests {
    use super::parse_tiktok_video_url;

    #[test]
    fn accepts_only_public_tiktok_video_links() {
        assert_eq!(
            parse_tiktok_video_url("https://tiktok.com/@a.b/video/123/?lang=vi"),
            Some((
                "https://www.tiktok.com/@a.b/video/123".to_string(),
                "a.b".to_string(),
                "123".to_string()
            ))
        );
        for bad in [
            "http://www.tiktok.com/@a/video/1",
            "https://evil.com/@a/video/1",
            "https://www.tiktok.com/@a/photo/1",
            "https://www.tiktok.com/a/video/1",
            "https://www.tiktok.com/@a/video/12x",
            "not a url",
        ] {
            assert_eq!(parse_tiktok_video_url(bad), None, "{bad}");
        }
    }
}
