use std::collections::{BTreeSet, HashMap, HashSet};

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BudgetMode {
    Saving,
    Comfort,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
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
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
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
}

#[derive(Debug, Clone, Deserialize)]
pub struct GenerateItineraryRequest {
    pub destination_id: String,
    pub days: u8,
    pub budget_mode: BudgetMode,
    #[serde(default)]
    pub preferences: Vec<String>,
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
    pub est_cost_is_estimate: bool,
    pub days: Vec<ItineraryDay>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ItineraryDay {
    pub day_number: u8,
    pub day_est_cost: i64,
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
}

#[derive(Debug, Clone)]
pub struct PlaceRecord {
    pub place_id: String,
    pub name: String,
    pub place_type: PlaceType,
    pub budget_tier: BudgetTier,
    pub est_cost: i64,
    pub avg_duration_mins: i32,
    pub lat: f64,
    pub lng: f64,
    pub tags: Vec<String>,
}

struct PlannedSlot {
    time_slot: &'static str,
    place_id: String,
}

fn normalize_preferences(preferences: &[String]) -> Vec<String> {
    let unique: BTreeSet<String> = preferences
        .iter()
        .map(|p| p.trim().to_string())
        .filter(|p| !p.is_empty())
        .collect();
    unique.into_iter().collect()
}

fn score_place(place: &PlaceRecord, budget_mode: BudgetMode, preferences: &[String]) -> i32 {
    let tier_score = match (budget_mode, place.budget_tier) {
        (BudgetMode::Saving, BudgetTier::Saving) => 30,
        (BudgetMode::Saving, BudgetTier::Moderate) => 15,
        (BudgetMode::Saving, BudgetTier::Comfort) => -20,
        (BudgetMode::Comfort, BudgetTier::Comfort) => 30,
        (BudgetMode::Comfort, BudgetTier::Moderate) => 15,
        (BudgetMode::Comfort, BudgetTier::Saving) => 0,
    };

    let pref_matches = preferences
        .iter()
        .filter(|pref| place.tags.iter().any(|tag| tag == *pref))
        .count() as i32;

    tier_score + pref_matches * 10
}

fn rank_candidates<'a>(
    places: &'a [PlaceRecord],
    place_type: PlaceType,
    budget_mode: BudgetMode,
    preferences: &[String],
) -> Vec<&'a PlaceRecord> {
    let mut filtered: Vec<&PlaceRecord> = places
        .iter()
        .filter(|place| place.place_type == place_type)
        .collect();

    filtered.sort_by(|a, b| {
        let score_cmp =
            score_place(b, budget_mode, preferences).cmp(&score_place(a, budget_mode, preferences));
        if score_cmp != std::cmp::Ordering::Equal {
            return score_cmp;
        }
        match budget_mode {
            BudgetMode::Saving => a
                .est_cost
                .cmp(&b.est_cost)
                .then_with(|| a.place_id.cmp(&b.place_id)),
            BudgetMode::Comfort => b
                .est_cost
                .cmp(&a.est_cost)
                .then_with(|| a.place_id.cmp(&b.place_id)),
        }
    });

    filtered
}

fn pick_next_place_id(
    candidates: &[&PlaceRecord],
    trip_used: &mut HashSet<String>,
    day_used: &mut HashSet<String>,
) -> Option<String> {
    let chosen = candidates
        .iter()
        .find(|p| !trip_used.contains(&p.place_id) && !day_used.contains(&p.place_id))
        .or_else(|| candidates.iter().find(|p| !day_used.contains(&p.place_id)))?;

    trip_used.insert(chosen.place_id.clone());
    day_used.insert(chosen.place_id.clone());
    Some(chosen.place_id.clone())
}

fn push_slot(
    slots: &mut Vec<PlannedSlot>,
    time_slot: &'static str,
    primary: &[&PlaceRecord],
    fallback: Option<&[&PlaceRecord]>,
    trip_used: &mut HashSet<String>,
    day_used: &mut HashSet<String>,
) {
    let picked = pick_next_place_id(primary, trip_used, day_used).or_else(|| {
        fallback.and_then(|candidates| pick_next_place_id(candidates, trip_used, day_used))
    });
    if let Some(place_id) = picked {
        slots.push(PlannedSlot {
            time_slot,
            place_id,
        });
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
    let sightseeing = rank_candidates(
        places,
        PlaceType::Sightseeing,
        request.budget_mode,
        &preferences,
    );
    let eating = rank_candidates(places, PlaceType::Eating, request.budget_mode, &preferences);
    let cafes = rank_candidates(places, PlaceType::Cafe, request.budget_mode, &preferences);
    let lodging = rank_candidates(
        places,
        PlaceType::Lodging,
        request.budget_mode,
        &preferences,
    );

    let place_index: HashMap<&str, &PlaceRecord> =
        places.iter().map(|p| (p.place_id.as_str(), p)).collect();

    let mut trip_used_ids = HashSet::new();
    let mut days = Vec::with_capacity(request.days as usize);

    for day_number in 1..=request.days {
        let mut day_used_ids = HashSet::new();
        let mut planned_slots: Vec<PlannedSlot> = Vec::new();

        push_slot(
            &mut planned_slots,
            "morning",
            &sightseeing,
            None,
            &mut trip_used_ids,
            &mut day_used_ids,
        );
        push_slot(
            &mut planned_slots,
            "lunch",
            &eating,
            None,
            &mut trip_used_ids,
            &mut day_used_ids,
        );
        push_slot(
            &mut planned_slots,
            "afternoon",
            &cafes,
            Some(&sightseeing),
            &mut trip_used_ids,
            &mut day_used_ids,
        );
        push_slot(
            &mut planned_slots,
            "evening",
            &eating,
            None,
            &mut trip_used_ids,
            &mut day_used_ids,
        );
        if let Some(lodging_place) = lodging.first() {
            planned_slots.push(PlannedSlot {
                time_slot: "night",
                place_id: lodging_place.place_id.clone(),
            });
        }

        // Guardrail: hydrate every stop solely from DB records by place_id, never invent values.
        let mut items = Vec::with_capacity(planned_slots.len());
        let mut day_est_cost: i64 = 0;

        for (idx, slot) in planned_slots.into_iter().enumerate() {
            if let Some(record) = place_index.get(slot.place_id.as_str()) {
                day_est_cost += record.est_cost;
                items.push(ItineraryItem {
                    order: (idx + 1) as u16,
                    time_slot: slot.time_slot.to_string(),
                    place_id: record.place_id.clone(),
                    name: record.name.clone(),
                    place_type: record.place_type,
                    budget_tier: record.budget_tier,
                    lat: record.lat,
                    lng: record.lng,
                    avg_duration_mins: record.avg_duration_mins,
                    est_cost: record.est_cost,
                });
            }
        }

        if items.is_empty() {
            return None;
        }

        days.push(ItineraryDay {
            day_number,
            day_est_cost,
            items,
        });
    }

    let total_est_cost = days.iter().map(|d| d.day_est_cost).sum();

    Some(Itinerary {
        destination_id: request.destination_id.trim().to_string(),
        destination_name,
        days_count: request.days,
        budget_mode: request.budget_mode,
        preferences,
        currency: "VND".to_string(),
        total_est_cost,
        est_cost_is_estimate: true,
        days,
    })
}
