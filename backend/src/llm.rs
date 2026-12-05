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
    SelectedDaySlots, SelectedSlot, TimeSlot, clean_review_text, hydrate_selected_itinerary,
    plan_grounded_days,
};
pub use crate::domain::{sanitize_preferences, strip_pii};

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
    pub time_slot: TimeSlot,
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
    #[serde(skip_serializing_if = "Option::is_none")]
    pub est_cost: Option<i64>,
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
         The candidates are the Places of an already-planned itinerary: only reorder them across \
         time slots and days, using every candidate place_id and nothing else. \
         Never invent Place names, place_ids, coordinates, prices, or Reviews. \
         Return valid JSON matching the exact schema with days 1..={days} and non-empty items per day. \
         Never repeat a non-lodging place_id across or within days. \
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
            {
                return Err(format!(
                    "duplicate non-lodging place_id '{}' across days",
                    record.place_id
                ));
            }
            slots.push(SelectedSlot {
                time_slot: slot.time_slot,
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
) -> Option<(Itinerary, bool)> {
    // Story 49: the deterministic plan is primary; the LLM may only reorder its Places.
    let plan = plan_grounded_days(request, places)?;
    let fallback = |cacheable: bool| {
        hydrate_selected_itinerary(request, destination_name.clone(), places, &plan)
            .map(|itinerary| (itinerary, cacheable))
    };
    let planned_ids: HashSet<&str> = plan
        .iter()
        .flat_map(|day| &day.items)
        .map(|slot| slot.place_id.as_str())
        .collect();
    let plan_places: Vec<PlaceRecord> = places
        .iter()
        .filter(|p| planned_ids.contains(p.place_id.as_str()))
        .cloned()
        .collect();
    let validate = |raw_json: &str| {
        parse_and_validate(raw_json, request.days, &plan_places).and_then(|selected| {
            let selected_ids: HashSet<&str> = selected
                .iter()
                .flat_map(|day| &day.items)
                .map(|slot| slot.place_id.as_str())
                .collect();
            match planned_ids.iter().find(|id| !selected_ids.contains(*id)) {
                Some(missing) => Err(format!("planned place_id '{missing}' is missing")),
                None => Ok(selected),
            }
        })
    };

    let first_prompt = build_anonymized_prompt(request, &destination_name, &plan_places, None);
    let first_result = llm.plan_itinerary(&first_prompt).await;

    let retry_error = match first_result {
        Ok(raw_json) => match validate(&raw_json) {
            Ok(selected_days) => {
                if let Some(itinerary) = hydrate_selected_itinerary(
                    request,
                    destination_name.clone(),
                    places,
                    &selected_days,
                ) {
                    return Some((itinerary, true));
                }
                "hydration failed for selected place_ids".to_string()
            }
            Err(validation_err) => validation_err,
        },
        Err(LlmClientError::NotConfigured) => return fallback(true),
        Err(_) => return fallback(false),
    };

    // Retry once on malformed JSON or validation failure with correction details.
    let retry_prompt =
        build_anonymized_prompt(request, &destination_name, &plan_places, Some(retry_error));
    if let Ok(raw_json) = llm.plan_itinerary(&retry_prompt).await
        && let Ok(selected_days) = validate(&raw_json)
        && let Some(itinerary) =
            hydrate_selected_itinerary(request, destination_name.clone(), places, &selected_days)
    {
        return Some((itinerary, true));
    }

    fallback(false)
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

pub(crate) fn build_http_client(
    timeout: Duration,
    user_agent: Option<&str>,
) -> Result<reqwest::Client, reqwest::Error> {
    let mut builder = reqwest::Client::builder().timeout(timeout);
    if let Some(ua) = user_agent {
        builder = builder.user_agent(ua);
    }
    builder.build()
}

async fn post_json_with_header(
    http: &reqwest::Client,
    endpoint: &str,
    header_name: &str,
    header_value: &str,
    body: &Value,
) -> Result<Value, LlmClientError> {
    let response = http
        .post(endpoint)
        .header(header_name, header_value)
        .json(body)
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

    serde_json::from_str(&text).map_err(|err| LlmClientError::InvalidResponse(err.to_string()))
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
            http: build_http_client(timeout, None).unwrap_or_else(|_| reqwest::Client::new()),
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

            let auth_header = format!("Bearer {}", self.api_key);
            let parsed =
                post_json_with_header(&self.http, &endpoint, "authorization", &auth_header, &body)
                    .await?;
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
            http: build_http_client(timeout, None).unwrap_or_else(|_| reqwest::Client::new()),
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

            let parsed = post_json_with_header(
                &self.http,
                &endpoint,
                "x-goog-api-key",
                &self.api_key,
                &body,
            )
            .await?;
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
