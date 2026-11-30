use std::collections::{HashMap, HashSet};
use std::fmt;
use std::future::Future;
use std::pin::Pin;
use std::sync::Arc;
use std::time::Duration;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::domain::{
    BudgetMode, BudgetTier, GenerateItineraryRequest, Itinerary, PlaceRecord, PlaceType,
    SelectedDaySlots, SelectedSlot, build_grounded_itinerary, clean_review_text,
    hydrate_selected_itinerary, normalize_preferences,
};

pub const DEFAULT_OPENAI_BASE_URL: &str = "https://api.openai.com/v1";
pub const DEFAULT_OPENAI_MODEL: &str = "gpt-4.1-nano";
pub const DEFAULT_GEMINI_BASE_URL: &str = "https://generativelanguage.googleapis.com/v1beta";
pub const DEFAULT_GEMINI_MODEL: &str = "gemini-2.5-flash-lite";
pub const DEFAULT_LLM_TIMEOUT_MS: u64 = 12_000;

const MIN_TIMEOUT_MS: u64 = 100;
const MAX_TIMEOUT_MS: u64 = 60_000;
const MAX_REVIEW_TIPS_PER_CANDIDATE: usize = 3;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LlmClientError {
    NotConfigured,
    Timeout,
    HttpStatus(u16, String),
    Transport(String),
    InvalidResponse(String),
}

impl fmt::Display for LlmClientError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::NotConfigured => write!(f, "LLM provider is not configured"),
            Self::Timeout => write!(f, "LLM provider request timed out"),
            Self::HttpStatus(code, body) => {
                write!(f, "LLM provider returned HTTP {code}: {body}")
            }
            Self::Transport(msg) => write!(f, "LLM provider transport error: {msg}"),
            Self::InvalidResponse(msg) => write!(f, "LLM provider invalid response: {msg}"),
        }
    }
}

impl std::error::Error for LlmClientError {}

pub type LlmFuture<'a> = Pin<Box<dyn Future<Output = Result<String, LlmClientError>> + Send + 'a>>;

pub trait LlmPlannerClient: Send + Sync {
    fn provider_name(&self) -> &str;
    fn plan_itinerary<'a>(&'a self, prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a>;
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LlmSelectedSlot {
    pub time_slot: String,
    pub place_id: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LlmSelectedDay {
    pub day_number: u8,
    pub items: Vec<LlmSelectedSlot>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LlmItinerarySelection {
    pub days: Vec<LlmSelectedDay>,
}

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct LlmPlaceCandidate {
    pub place_id: String,
    pub name: String,
    pub place_type: PlaceType,
    pub budget_tier: BudgetTier,
    pub est_cost: i64,
    pub avg_duration_mins: i32,
    pub lat: f64,
    pub lng: f64,
    pub cluster_id: Option<i32>,
    pub tags: Vec<String>,
    pub review_tips: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct LlmPlanningPrompt {
    pub destination_id: String,
    pub destination_name: String,
    pub days: u8,
    pub budget_mode: BudgetMode,
    pub preferences: Vec<String>,
    pub candidates: Vec<LlmPlaceCandidate>,
    pub system_instructions: String,
    pub user_prompt: String,
    pub retry_error: Option<String>,
}

pub fn itinerary_selection_json_schema() -> Value {
    json!({
        "type": "object",
        "additionalProperties": false,
        "required": ["days"],
        "properties": {
            "days": {
                "type": "array",
                "items": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["day_number", "items"],
                    "properties": {
                        "day_number": {
                            "type": "integer"
                        },
                        "items": {
                            "type": "array",
                            "items": {
                                "type": "object",
                                "additionalProperties": false,
                                "required": ["time_slot", "place_id"],
                                "properties": {
                                    "time_slot": {
                                        "type": "string",
                                        "enum": ["morning", "lunch", "afternoon", "evening", "night"]
                                    },
                                    "place_id": {
                                        "type": "string"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    })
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

fn collect_candidate_review_tips(place: &PlaceRecord) -> Vec<String> {
    let mut tips = Vec::new();
    let mut seen = HashSet::new();

    for chunk in &place.review_chunks {
        for raw_tip in [
            chunk.highlight_food.as_deref(),
            chunk.cost_tip.as_deref(),
            chunk.experience_note.as_deref(),
        ]
        .into_iter()
        .flatten()
        {
            if tips.len() >= MAX_REVIEW_TIPS_PER_CANDIDATE {
                return tips;
            }
            let cleaned = strip_pii(&clean_review_text(raw_tip));
            if !cleaned.is_empty() && seen.insert(cleaned.to_ascii_lowercase()) {
                tips.push(cleaned);
            }
        }
    }

    tips
}

pub fn build_anonymized_prompt(
    request: &GenerateItineraryRequest,
    destination_name: &str,
    places: &[PlaceRecord],
    retry_error: Option<String>,
) -> LlmPlanningPrompt {
    let destination_id = strip_pii(request.destination_id.trim());
    let destination_name_clean = strip_pii(destination_name.trim());
    let preferences = sanitize_preferences(&request.preferences);

    let candidates: Vec<LlmPlaceCandidate> = places
        .iter()
        .map(|place| LlmPlaceCandidate {
            place_id: place.place_id.clone(),
            name: place.name.clone(),
            place_type: place.place_type,
            budget_tier: place.budget_tier,
            est_cost: place.est_cost,
            avg_duration_mins: place.avg_duration_mins,
            lat: place.lat,
            lng: place.lng,
            cluster_id: place.cluster_id,
            tags: place.tags.clone(),
            review_tips: collect_candidate_review_tips(place),
        })
        .collect();

    let budget_guidance = match request.budget_mode {
        BudgetMode::Saving => {
            "BudgetMode is SAVING: prioritize lower-cost eating, sightseeing, cafe, and lodging \
             candidates (preferring saving and moderate BudgetTier items), group stops by shared \
             cluster_id to keep movement compact and walkable/motorbike-friendly, and respect \
             Review cost tips. Keep BudgetTier distinct from BudgetMode: if preferences strongly \
             favor a moderate or comfort Place, it may still be selected."
        }
        BudgetMode::Comfort => {
            "BudgetMode is COMFORT: prioritize comfort, unhurried pace (longer avg_duration_mins), \
             rest, lodging quality, and scenic/relaxing experiences (preferring comfort and \
             moderate BudgetTier items). Keep BudgetTier distinct from BudgetMode: preferences \
             remain independent and cross-tier items stay eligible when strongly favored."
        }
    };

    let system_instructions = format!(
        "You are a grounded Vietnam travel itinerary selector. \
         Select and order ONLY existing place_id values from the provided candidate list. \
         Never invent Place names, place_ids, coordinates, prices, or Reviews. \
         Return valid JSON matching the exact schema with days 1..={days} and non-empty items per day. \
         Avoid repeating non-lodging place_ids across or within days when sufficient candidates exist. \
         {budget_guidance}",
        days = request.days
    );

    let prompt_payload = json!({
        "destination_id": destination_id,
        "destination_name": destination_name_clean,
        "days": request.days,
        "budget_mode": request.budget_mode,
        "preferences": preferences,
        "candidates": candidates,
        "retry_correction": retry_error,
    });

    let user_prompt = format!(
        "Select ordered stops per day using ONLY the supplied candidate place_ids:\n{}",
        prompt_payload
    );

    LlmPlanningPrompt {
        destination_id,
        destination_name: destination_name_clean,
        days: request.days,
        budget_mode: request.budget_mode,
        preferences,
        candidates,
        system_instructions,
        user_prompt,
        retry_error,
    }
}

fn validate_llm_selection(
    selection: &LlmItinerarySelection,
    expected_days: u8,
    places: &[PlaceRecord],
) -> Result<Vec<SelectedDaySlots>, String> {
    if selection.days.len() != expected_days as usize {
        return Err(format!(
            "expected {} days, got {}",
            expected_days,
            selection.days.len()
        ));
    }

    let place_by_id: HashMap<&str, &PlaceRecord> =
        places.iter().map(|p| (p.place_id.as_str(), p)).collect();
    let distinct_non_lodging_count = places
        .iter()
        .filter(|p| p.place_type != PlaceType::Lodging)
        .count();

    let total_non_lodging_slots: usize = selection
        .days
        .iter()
        .flat_map(|d| d.items.iter())
        .filter(|slot| {
            place_by_id
                .get(slot.place_id.as_str())
                .is_some_and(|p| p.place_type != PlaceType::Lodging)
        })
        .count();
    let disallow_cross_day_non_lodging_dups = total_non_lodging_slots <= distinct_non_lodging_count;

    let mut seen_days = HashSet::new();
    let mut trip_non_lodging_used = HashSet::new();
    let mut ordered_days: Vec<&LlmSelectedDay> = selection.days.iter().collect();
    ordered_days.sort_by_key(|d| d.day_number);

    let mut validated = Vec::with_capacity(ordered_days.len());
    for (idx, day) in ordered_days.iter().enumerate() {
        let expected_day_num = (idx + 1) as u8;
        if day.day_number != expected_day_num || !seen_days.insert(day.day_number) {
            return Err(format!(
                "invalid or duplicate day_number {}; expected 1..={}",
                day.day_number, expected_days
            ));
        }
        if day.items.is_empty() {
            return Err(format!("day {} has no items", day.day_number));
        }

        let mut day_used = HashSet::new();
        let mut slots = Vec::with_capacity(day.items.len());
        for slot in &day.items {
            let time_slot = slot.time_slot.trim();
            if time_slot.is_empty() || time_slot.len() > 32 {
                return Err(format!("invalid time_slot '{}'", slot.time_slot));
            }
            let Some(record) = place_by_id.get(slot.place_id.as_str()).copied() else {
                return Err(format!("unknown place_id '{}'", slot.place_id));
            };
            if !day_used.insert(record.place_id.as_str()) {
                return Err(format!(
                    "duplicate place_id '{}' within day {}",
                    record.place_id, day.day_number
                ));
            }
            if record.place_type != PlaceType::Lodging
                && !trip_non_lodging_used.insert(record.place_id.as_str())
                && disallow_cross_day_non_lodging_dups
            {
                return Err(format!(
                    "duplicate non-lodging place_id '{}' across days",
                    record.place_id
                ));
            }
            slots.push(SelectedSlot {
                time_slot: time_slot.to_string(),
                place_id: record.place_id.clone(),
            });
        }

        validated.push(SelectedDaySlots {
            day_number: day.day_number,
            items: slots,
        });
    }

    Ok(validated)
}

fn parse_and_validate(
    raw_json: &str,
    expected_days: u8,
    places: &[PlaceRecord],
) -> Result<Vec<SelectedDaySlots>, String> {
    let parsed: LlmItinerarySelection = serde_json::from_str(raw_json.trim())
        .map_err(|err| format!("malformed structured JSON: {err}"))?;
    validate_llm_selection(&parsed, expected_days, places)
}

pub async fn generate_grounded_itinerary_with_llm(
    llm: &dyn LlmPlannerClient,
    request: &GenerateItineraryRequest,
    destination_name: String,
    places: &[PlaceRecord],
) -> Option<Itinerary> {
    if places.is_empty() {
        return None;
    }

    let first_prompt = build_anonymized_prompt(request, &destination_name, places, None);
    let first_result = llm.plan_itinerary(&first_prompt).await;

    let retry_error = match first_result {
        Ok(raw_json) => match parse_and_validate(&raw_json, request.days, places) {
            Ok(selected_days) => {
                if let Some(itinerary) = hydrate_selected_itinerary(
                    request,
                    destination_name.clone(),
                    places,
                    &selected_days,
                ) {
                    return Some(itinerary);
                }
                "hydration failed for selected place_ids".to_string()
            }
            Err(validation_err) => validation_err,
        },
        Err(LlmClientError::NotConfigured) => {
            return build_grounded_itinerary(request, destination_name, places);
        }
        Err(_) => {
            return build_grounded_itinerary(request, destination_name, places);
        }
    };

    // Retry once on malformed JSON or validation failure with correction details.
    let retry_prompt =
        build_anonymized_prompt(request, &destination_name, places, Some(retry_error));
    if let Ok(raw_json) = llm.plan_itinerary(&retry_prompt).await
        && let Ok(selected_days) = parse_and_validate(&raw_json, request.days, places)
        && let Some(itinerary) =
            hydrate_selected_itinerary(request, destination_name.clone(), places, &selected_days)
    {
        return Some(itinerary);
    }

    build_grounded_itinerary(request, destination_name, places)
}

pub struct NoopFallbackLlmClient;

impl LlmPlannerClient for NoopFallbackLlmClient {
    fn provider_name(&self) -> &str {
        "noop-fallback"
    }

    fn plan_itinerary<'a>(&'a self, _prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a> {
        Box::pin(async { Err(LlmClientError::NotConfigured) })
    }
}

fn build_http_client(timeout: Duration) -> reqwest::Client {
    reqwest::Client::builder()
        .timeout(timeout)
        .build()
        .unwrap_or_else(|_| reqwest::Client::new())
}

#[derive(Debug, Clone)]
pub struct OpenAiStructuredClient {
    http: reqwest::Client,
    api_key: String,
    base_url: String,
    model: String,
}

impl OpenAiStructuredClient {
    pub fn new(
        api_key: impl Into<String>,
        base_url: impl Into<String>,
        model: impl Into<String>,
        timeout: Duration,
    ) -> Self {
        Self {
            http: build_http_client(timeout),
            api_key: api_key.into(),
            base_url: base_url.into().trim_end_matches('/').to_string(),
            model: model.into(),
        }
    }
}

impl LlmPlannerClient for OpenAiStructuredClient {
    fn provider_name(&self) -> &str {
        "openai-structured"
    }

    fn plan_itinerary<'a>(&'a self, prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a> {
        Box::pin(async move {
            let endpoint = format!("{}/chat/completions", self.base_url);
            let body = json!({
                "model": self.model,
                "temperature": 0.2,
                "messages": [
                    { "role": "system", "content": prompt.system_instructions },
                    { "role": "user", "content": prompt.user_prompt }
                ],
                "response_format": {
                    "type": "json_schema",
                    "json_schema": {
                        "name": "itinerary_selection",
                        "strict": true,
                        "schema": itinerary_selection_json_schema()
                    }
                }
            });

            let response = self
                .http
                .post(&endpoint)
                .bearer_auth(&self.api_key)
                .json(&body)
                .send()
                .await
                .map_err(map_reqwest_error)?;

            let status = response.status();
            let text = response
                .text()
                .await
                .map_err(|err| LlmClientError::Transport(err.to_string()))?;
            if !status.is_success() {
                return Err(LlmClientError::HttpStatus(status.as_u16(), text));
            }

            let parsed: Value = serde_json::from_str(&text)
                .map_err(|err| LlmClientError::InvalidResponse(err.to_string()))?;
            let content = parsed
                .get("choices")
                .and_then(Value::as_array)
                .and_then(|arr| arr.first())
                .and_then(|choice| choice.get("message"))
                .and_then(|msg| msg.get("content"))
                .and_then(Value::as_str)
                .ok_or_else(|| {
                    LlmClientError::InvalidResponse(
                        "missing choices[0].message.content".to_string(),
                    )
                })?;

            Ok(content.to_string())
        })
    }
}

#[derive(Debug, Clone)]
pub struct GeminiStructuredClient {
    http: reqwest::Client,
    api_key: String,
    base_url: String,
    model: String,
}

impl GeminiStructuredClient {
    pub fn new(
        api_key: impl Into<String>,
        base_url: impl Into<String>,
        model: impl Into<String>,
        timeout: Duration,
    ) -> Self {
        Self {
            http: build_http_client(timeout),
            api_key: api_key.into(),
            base_url: base_url.into().trim_end_matches('/').to_string(),
            model: model.into(),
        }
    }
}

impl LlmPlannerClient for GeminiStructuredClient {
    fn provider_name(&self) -> &str {
        "gemini-structured"
    }

    fn plan_itinerary<'a>(&'a self, prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a> {
        Box::pin(async move {
            let endpoint = format!("{}/models/{}:generateContent", self.base_url, self.model);
            let body = json!({
                "system_instruction": {
                    "parts": [{ "text": prompt.system_instructions }]
                },
                "contents": [
                    {
                        "role": "user",
                        "parts": [{ "text": prompt.user_prompt }]
                    }
                ],
                "generation_config": {
                    "temperature": 0.2,
                    "response_mime_type": "application/json",
                    "response_json_schema": itinerary_selection_json_schema()
                }
            });

            let response = self
                .http
                .post(&endpoint)
                .header("x-goog-api-key", &self.api_key)
                .json(&body)
                .send()
                .await
                .map_err(map_reqwest_error)?;

            let status = response.status();
            let text = response
                .text()
                .await
                .map_err(|err| LlmClientError::Transport(err.to_string()))?;
            if !status.is_success() {
                return Err(LlmClientError::HttpStatus(status.as_u16(), text));
            }

            let parsed: Value = serde_json::from_str(&text)
                .map_err(|err| LlmClientError::InvalidResponse(err.to_string()))?;
            let content = parsed
                .get("candidates")
                .and_then(Value::as_array)
                .and_then(|arr| arr.first())
                .and_then(|cand| cand.get("content"))
                .and_then(|content| content.get("parts"))
                .and_then(Value::as_array)
                .and_then(|parts| parts.first())
                .and_then(|part| part.get("text"))
                .and_then(Value::as_str)
                .ok_or_else(|| {
                    LlmClientError::InvalidResponse(
                        "missing candidates[0].content.parts[0].text".to_string(),
                    )
                })?;

            Ok(content.to_string())
        })
    }
}

fn map_reqwest_error(err: reqwest::Error) -> LlmClientError {
    if err.is_timeout() {
        LlmClientError::Timeout
    } else {
        LlmClientError::Transport(err.to_string())
    }
}

fn timeout_from_env() -> Duration {
    let ms = std::env::var("LLM_TIMEOUT_MS")
        .ok()
        .and_then(|raw| raw.trim().parse::<u64>().ok())
        .unwrap_or(DEFAULT_LLM_TIMEOUT_MS)
        .clamp(MIN_TIMEOUT_MS, MAX_TIMEOUT_MS);
    Duration::from_millis(ms)
}

fn non_empty_env(name: &str) -> Option<String> {
    std::env::var(name)
        .ok()
        .map(|val| val.trim().to_string())
        .filter(|val| !val.is_empty())
}

fn openai_client_from_env(timeout: Duration) -> Option<Arc<dyn LlmPlannerClient>> {
    non_empty_env("OPENAI_API_KEY").map(|api_key| {
        Arc::new(OpenAiStructuredClient::new(
            api_key,
            non_empty_env("LLM_BASE_URL").unwrap_or_else(|| DEFAULT_OPENAI_BASE_URL.to_string()),
            non_empty_env("LLM_MODEL").unwrap_or_else(|| DEFAULT_OPENAI_MODEL.to_string()),
            timeout,
        )) as Arc<dyn LlmPlannerClient>
    })
}

fn gemini_client_from_env(timeout: Duration) -> Option<Arc<dyn LlmPlannerClient>> {
    non_empty_env("GEMINI_API_KEY").map(|api_key| {
        Arc::new(GeminiStructuredClient::new(
            api_key,
            non_empty_env("LLM_BASE_URL").unwrap_or_else(|| DEFAULT_GEMINI_BASE_URL.to_string()),
            non_empty_env("LLM_MODEL").unwrap_or_else(|| DEFAULT_GEMINI_MODEL.to_string()),
            timeout,
        )) as Arc<dyn LlmPlannerClient>
    })
}

pub fn llm_client_from_env() -> Arc<dyn LlmPlannerClient> {
    let timeout = timeout_from_env();
    let provider_override = non_empty_env("LLM_PROVIDER").map(|v| v.to_ascii_lowercase());

    match provider_override.as_deref() {
        Some("none") | Some("fallback") => Arc::new(NoopFallbackLlmClient),
        Some("gemini") => {
            gemini_client_from_env(timeout).unwrap_or_else(|| Arc::new(NoopFallbackLlmClient))
        }
        Some("openai") => {
            openai_client_from_env(timeout).unwrap_or_else(|| Arc::new(NoopFallbackLlmClient))
        }
        _ => openai_client_from_env(timeout)
            .or_else(|| gemini_client_from_env(timeout))
            .unwrap_or_else(|| Arc::new(NoopFallbackLlmClient)),
    }
}
