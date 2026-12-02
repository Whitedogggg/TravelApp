use std::collections::{BTreeSet, HashMap};
use std::sync::Mutex;
use std::time::{Duration, Instant};

use crate::domain::{
    BudgetMode, BudgetTier, GenerateItineraryRequest, Itinerary, PlaceType, sanitize_preferences,
};

const DEFAULT_CACHE_TTL: Duration = Duration::from_secs(60);
const DEFAULT_MAX_ENTRIES: usize = 256;

/// Cache key built strictly from normalized non-PII itinerary request parameters.
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct NormalizedTemplateKey {
    pub destination_id: String,
    pub days: u8,
    pub travelers: u8,
    pub budget_mode: BudgetMode,
    pub preferences: Vec<String>,
    pub radius_meters_rounded: Option<i64>,
    pub center_lat_micro: Option<i64>,
    pub center_lng_micro: Option<i64>,
    pub place_types: Vec<PlaceType>,
    pub budget_tiers: Vec<BudgetTier>,
}

impl NormalizedTemplateKey {
    pub fn from_request(request: &GenerateItineraryRequest) -> Self {
        let place_types: BTreeSet<PlaceType> = request.place_types.iter().copied().collect();
        let budget_tiers: BTreeSet<BudgetTier> = request.budget_tiers.iter().copied().collect();
        Self {
            destination_id: request.destination_id.trim().to_string(),
            days: request.days,
            travelers: request.travelers,
            budget_mode: request.budget_mode,
            preferences: sanitize_preferences(&request.preferences),
            radius_meters_rounded: request.radius_km.map(|r| (r * 1000.0).round() as i64),
            center_lat_micro: request
                .center_lat
                .map(|lat| (lat * 1_000_000.0).round() as i64),
            center_lng_micro: request
                .center_lng
                .map(|lng| (lng * 1_000_000.0).round() as i64),
            place_types: place_types.into_iter().collect(),
            budget_tiers: budget_tiers.into_iter().collect(),
        }
    }
}

struct CachedEntry {
    itinerary: Itinerary,
    inserted_at: Instant,
}

/// In-process short-TTL cache for normalized non-PII itinerary templates.
pub struct ItineraryTemplateCache {
    ttl: Duration,
    max_entries: usize,
    entries: Mutex<HashMap<NormalizedTemplateKey, CachedEntry>>,
}

impl Default for ItineraryTemplateCache {
    fn default() -> Self {
        Self::new(DEFAULT_CACHE_TTL, DEFAULT_MAX_ENTRIES)
    }
}

impl ItineraryTemplateCache {
    pub fn new(ttl: Duration, max_entries: usize) -> Self {
        Self {
            ttl,
            max_entries: max_entries.max(1),
            entries: Mutex::new(HashMap::new()),
        }
    }

    pub fn get(&self, key: &NormalizedTemplateKey) -> Option<Itinerary> {
        let now = Instant::now();
        let mut guard = self.entries.lock().expect("lock itinerary cache");
        if let Some(entry) = guard.get(key) {
            if now.duration_since(entry.inserted_at) < self.ttl {
                return Some(entry.itinerary.clone());
            }
            guard.remove(key);
        }
        None
    }

    pub fn insert(&self, key: NormalizedTemplateKey, mut itinerary: Itinerary) {
        let now = Instant::now();
        // Ensure no unsanitized preference/PII value ever enters cached payloads.
        itinerary.preferences = key.preferences.clone();

        let mut guard = self.entries.lock().expect("lock itinerary cache");
        guard.retain(|_, entry| now.duration_since(entry.inserted_at) < self.ttl);

        if guard.len() >= self.max_entries
            && !guard.contains_key(&key)
            && let Some(oldest_key) = guard
                .iter()
                .min_by_key(|(_, entry)| entry.inserted_at)
                .map(|(k, _)| k.clone())
        {
            guard.remove(&oldest_key);
        }

        guard.insert(
            key,
            CachedEntry {
                itinerary,
                inserted_at: now,
            },
        );
    }
}
