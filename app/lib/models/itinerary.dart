T _parseWireEnum<T>(
  List<T> values,
  String Function(T) wireValueOf,
  String raw,
  String typeName,
) {
  return values.firstWhere(
    (value) => wireValueOf(value) == raw,
    orElse: () => throw FormatException('Unknown $typeName: $raw'),
  );
}

/// UI labels per `GLOSSARY.md` ("Người dùng thấy là"); wire values never reach the screen.
enum BudgetMode {
  saving('saving', 'Tiết kiệm'),
  comfort('comfort', 'Thoải mái');

  const BudgetMode(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static BudgetMode fromWire(String raw) =>
      _parseWireEnum(BudgetMode.values, (m) => m.wireValue, raw, 'BudgetMode');
}

enum BudgetTier {
  saving('saving', 'Rẻ'),
  moderate('moderate', 'Vừa'),
  comfort('comfort', 'Cao');

  const BudgetTier(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  /// "Mức giá: Rẻ / Vừa / Cao".
  String get priceLabel => 'Mức giá: $displayLabel';

  static BudgetTier fromWire(String raw) =>
      _parseWireEnum(BudgetTier.values, (t) => t.wireValue, raw, 'BudgetTier');
}

enum PlaceType {
  eating('eating', 'Ăn uống'),
  sightseeing('sightseeing', 'Tham quan'),
  lodging('lodging', 'Lưu trú'),
  cafe('cafe', 'Cà phê');

  const PlaceType(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static PlaceType fromWire(String raw) =>
      _parseWireEnum(PlaceType.values, (t) => t.wireValue, raw, 'PlaceType');
}

/// Bundled `Traveler` planning parameters shared across `Trang chủ` and `Bản đồ`.
class PlanningConfig {
  const PlanningConfig({
    this.days = 2,
    this.budgetMode = BudgetMode.saving,
    this.preferences = const ['good_food'],
  });

  final int days;
  final BudgetMode budgetMode;
  final List<String> preferences;
}

enum TimeSlot {
  morning('morning', 'Buổi sáng'),
  lunch('lunch', 'Buổi trưa'),
  afternoon('afternoon', 'Buổi chiều'),
  evening('evening', 'Buổi tối'),
  night('night', 'Ban đêm');

  const TimeSlot(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static TimeSlot fromWire(String raw) =>
      _parseWireEnum(TimeSlot.values, (t) => t.wireValue, raw, 'TimeSlot');
}

enum MovementMode {
  none('none', 'Không di chuyển'),
  walking('walking', 'Đi bộ'),
  motorbike('motorbike', 'Xe máy'),
  privateCar('private_car', 'Ô tô riêng');

  const MovementMode(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static MovementMode fromWire(String raw) => _parseWireEnum(
        MovementMode.values,
        (m) => m.wireValue,
        raw,
        'MovementMode',
      );
}

enum ReviewVerificationStatus {
  verified('verified'),
  unverified('unverified');

  const ReviewVerificationStatus(this.wireValue);
  final String wireValue;

  static ReviewVerificationStatus fromWire(String raw) => _parseWireEnum(
        ReviewVerificationStatus.values,
        (s) => s.wireValue,
        raw,
        'ReviewVerificationStatus',
      );
}

class ReviewSource {
  const ReviewSource({
    required this.sourceUrl,
    required this.attribution,
  });

  final String sourceUrl;
  final String attribution;

  factory ReviewSource.fromJson(Map<String, dynamic> json) {
    return ReviewSource(
      sourceUrl: json['source_url'] as String,
      attribution: json['attribution'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'source_url': sourceUrl,
        'attribution': attribution,
      };
}

class PlaceReviewSummary {
  const PlaceReviewSummary({
    required this.summary,
    required this.chunkCount,
    required this.highlightedFoods,
    required this.costTips,
    required this.experienceNotes,
    required this.verificationStatus,
    required this.sources,
  });

  final String summary;
  final int chunkCount;
  final List<String> highlightedFoods;
  final List<String> costTips;
  final List<String> experienceNotes;
  final ReviewVerificationStatus verificationStatus;
  final List<ReviewSource> sources;

  factory PlaceReviewSummary.fromJson(Map<String, dynamic> json) {
    List<String> parseStrings(String key) =>
        ((json[key] as List<dynamic>?) ?? const [])
            .map((entry) => entry as String)
            .toList();

    final rawSources = (json['sources'] as List<dynamic>?) ?? const [];
    return PlaceReviewSummary(
      summary: json['summary'] as String,
      chunkCount: (json['chunk_count'] as num).toInt(),
      highlightedFoods: parseStrings('highlighted_foods'),
      costTips: parseStrings('cost_tips'),
      experienceNotes: parseStrings('experience_notes'),
      verificationStatus: ReviewVerificationStatus.fromWire(
        json['verification_status'] as String,
      ),
      sources: rawSources
          .map((src) => ReviewSource.fromJson(src as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'chunk_count': chunkCount,
        'highlighted_foods': highlightedFoods,
        'cost_tips': costTips,
        'experience_notes': experienceNotes,
        'verification_status': verificationStatus.wireValue,
        'sources': sources.map((src) => src.toJson()).toList(),
      };
}

class CostBreakdown {
  const CostBreakdown({
    required this.food,
    required this.tickets,
    required this.movement,
    required this.lodging,
  });

  final int food;
  final int tickets;
  final int movement;
  final int lodging;

  int get total => food + tickets + movement + lodging;

  factory CostBreakdown.fromJson(Map<String, dynamic> json) {
    return CostBreakdown(
      food: (json['food'] as num?)?.toInt() ?? 0,
      tickets: (json['tickets'] as num?)?.toInt() ?? 0,
      movement: (json['movement'] as num?)?.toInt() ?? 0,
      lodging: (json['lodging'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'food': food,
        'tickets': tickets,
        'movement': movement,
        'lodging': lodging,
      };
}

/// Server default when a request omits `travelers`; also used for legacy snapshots.
const int defaultTravelers = 2;

class GenerateItineraryRequest {
  const GenerateItineraryRequest({
    required this.destinationId,
    required this.days,
    this.travelers = defaultTravelers,
    required this.budgetMode,
    this.preferences = const [],
    this.radiusKm,
    this.placeTypes = const [],
    this.budgetTiers = const [],
  });

  final String destinationId;
  final int days;
  final int travelers;
  final BudgetMode budgetMode;
  final List<String> preferences;
  final double? radiusKm;
  final List<PlaceType> placeTypes;
  final List<BudgetTier> budgetTiers;

  Map<String, dynamic> toJson() => {
        'destination_id': destinationId,
        'days': days,
        'travelers': travelers,
        'budget_mode': budgetMode.wireValue,
        'preferences': preferences,
        if (radiusKm != null) 'radius_km': radiusKm,
        if (placeTypes.isNotEmpty)
          'place_types': placeTypes.map((type) => type.wireValue).toList(),
        if (budgetTiers.isNotEmpty)
          'budget_tiers': budgetTiers.map((tier) => tier.wireValue).toList(),
      };
}

class ItineraryItem {
  const ItineraryItem({
    required this.order,
    required this.timeSlot,
    this.startTime,
    required this.placeId,
    required this.name,
    required this.placeType,
    required this.budgetTier,
    required this.lat,
    required this.lng,
    required this.avgDurationMins,
    this.durationIsEstimate = false,
    required this.estCost,
    required this.priceMin,
    required this.priceMax,
    required this.movementEstCost,
    required this.movementMode,
    this.distanceFromPrevKm,
    this.clusterId,
    this.reviewSummary,
    this.isSample = false,
  });

  final int order;
  final TimeSlot timeSlot;

  /// Local "HH:MM" start computed by the server; null in legacy snapshots.
  final String? startTime;
  final String placeId;
  final String name;
  final PlaceType placeType;
  final BudgetTier budgetTier;
  final double lat;
  final double lng;
  final int avgDurationMins;

  /// The duration is a general ingestion default, not one stated for this Place.
  final bool durationIsEstimate;
  /// Null when the Place price is unknown (often for real OSM Places).
  final int? estCost;
  final int? priceMin;
  final int? priceMax;
  final int movementEstCost;
  final MovementMode movementMode;
  final double? distanceFromPrevKm;
  final int? clusterId;
  final PlaceReviewSummary? reviewSummary;
  final bool isSample;

  factory ItineraryItem.fromJson(Map<String, dynamic> json) {
    final estCost = (json['est_cost'] as num?)?.toInt();
    final rawMovement = json['movement_mode'] as String?;
    final rawReview = json['review_summary'] as Map<String, dynamic>?;
    return ItineraryItem(
      order: (json['order'] as num).toInt(),
      timeSlot: TimeSlot.fromWire(json['time_slot'] as String),
      startTime: json['start_time'] as String?,
      placeId: json['place_id'] as String,
      name: json['name'] as String,
      placeType: PlaceType.fromWire(json['place_type'] as String),
      budgetTier: BudgetTier.fromWire(json['budget_tier'] as String),
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      avgDurationMins: (json['avg_duration_mins'] as num).toInt(),
      durationIsEstimate: json['duration_is_estimate'] as bool? ?? false,
      estCost: estCost,
      priceMin: (json['price_min'] as num?)?.toInt() ?? estCost,
      priceMax: (json['price_max'] as num?)?.toInt() ?? estCost,
      movementEstCost: (json['movement_est_cost'] as num?)?.toInt() ?? 0,
      movementMode:
          rawMovement != null ? MovementMode.fromWire(rawMovement) : MovementMode.none,
      distanceFromPrevKm: (json['distance_from_prev_km'] as num?)?.toDouble(),
      clusterId: (json['cluster_id'] as num?)?.toInt(),
      reviewSummary:
          rawReview != null ? PlaceReviewSummary.fromJson(rawReview) : null,
      isSample: json['is_sample'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'order': order,
        'time_slot': timeSlot.wireValue,
        if (startTime != null) 'start_time': startTime,
        'place_id': placeId,
        'name': name,
        'place_type': placeType.wireValue,
        'budget_tier': budgetTier.wireValue,
        'lat': lat,
        'lng': lng,
        'avg_duration_mins': avgDurationMins,
        if (durationIsEstimate) 'duration_is_estimate': true,
        if (estCost != null) 'est_cost': estCost,
        if (priceMin != null) 'price_min': priceMin,
        if (priceMax != null) 'price_max': priceMax,
        'movement_est_cost': movementEstCost,
        'movement_mode': movementMode.wireValue,
        if (distanceFromPrevKm != null)
          'distance_from_prev_km': distanceFromPrevKm,
        if (clusterId != null) 'cluster_id': clusterId,
        if (reviewSummary != null) 'review_summary': reviewSummary!.toJson(),
        if (isSample) 'is_sample': true,
      };
}

class ItineraryDay {
  const ItineraryDay({
    required this.dayNumber,
    required this.dayEstCost,
    required this.costBreakdown,
    required this.items,
  });

  final int dayNumber;
  final int dayEstCost;
  final CostBreakdown costBreakdown;
  final List<ItineraryItem> items;

  factory ItineraryDay.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>;
    return ItineraryDay(
      dayNumber: (json['day_number'] as num).toInt(),
      dayEstCost: (json['day_est_cost'] as num).toInt(),
      costBreakdown: CostBreakdown.fromJson(
        (json['cost_breakdown'] as Map<String, dynamic>?) ?? const {},
      ),
      items: rawItems
          .map((item) => ItineraryItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'day_number': dayNumber,
        'day_est_cost': dayEstCost,
        'cost_breakdown': costBreakdown.toJson(),
        'items': items.map((item) => item.toJson()).toList(),
      };
}

class Itinerary {
  const Itinerary({
    required this.destinationId,
    required this.destinationName,
    required this.daysCount,
    this.travelers = defaultTravelers,
    required this.budgetMode,
    required this.preferences,
    required this.currency,
    required this.totalEstCost,
    required this.costBreakdown,
    required this.estCostIsEstimate,
    required this.costLabel,
    this.sourceQualityNote,
    required this.days,
  });

  final String destinationId;
  final String destinationName;
  final int daysCount;
  final int travelers;
  final BudgetMode budgetMode;
  final List<String> preferences;
  final String currency;
  final int totalEstCost;
  final CostBreakdown costBreakdown;
  final bool estCostIsEstimate;
  final String costLabel;
  final String? sourceQualityNote;
  final List<ItineraryDay> days;

  factory Itinerary.fromJson(Map<String, dynamic> json) {
    final rawPrefs = (json['preferences'] as List<dynamic>?) ?? const [];
    final rawDays = json['days'] as List<dynamic>;
    return Itinerary(
      destinationId: json['destination_id'] as String,
      destinationName: json['destination_name'] as String,
      daysCount: (json['days_count'] as num).toInt(),
      travelers: (json['travelers'] as num?)?.toInt() ?? defaultTravelers,
      budgetMode: BudgetMode.fromWire(json['budget_mode'] as String),
      preferences: rawPrefs.map((pref) => pref as String).toList(),
      currency: json['currency'] as String,
      totalEstCost: (json['total_est_cost'] as num).toInt(),
      costBreakdown: CostBreakdown.fromJson(
        (json['cost_breakdown'] as Map<String, dynamic>?) ?? const {},
      ),
      estCostIsEstimate: json['est_cost_is_estimate'] as bool? ?? true,
      costLabel: json['cost_label'] as String? ??
          'Chi phí ước tính tham khảo, không phải giá cam kết.',
      sourceQualityNote: json['source_quality_note'] as String?,
      days: rawDays
          .map((day) => ItineraryDay.fromJson(day as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'destination_id': destinationId,
        'destination_name': destinationName,
        'days_count': daysCount,
        'travelers': travelers,
        'budget_mode': budgetMode.wireValue,
        'preferences': preferences,
        'currency': currency,
        'total_est_cost': totalEstCost,
        'cost_breakdown': costBreakdown.toJson(),
        'est_cost_is_estimate': estCostIsEstimate,
        'cost_label': costLabel,
        if (sourceQualityNote != null)
          'source_quality_note': sourceQualityNote,
        'days': days.map((day) => day.toJson()).toList(),
      };
}

String formatCurrency(int amount, String currency) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    if (i > 0 && remaining % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  final prefix = amount < 0 ? '-' : '';
  return '$prefix$buffer $currency';
}

String formatPriceRange(int minPrice, int maxPrice, String currency) {
  if (minPrice == 0 && maxPrice == 0) {
    return 'Miễn phí';
  }
  if (minPrice == maxPrice) {
    return formatCurrency(minPrice, currency);
  }
  return '${formatCurrency(minPrice, currency)} – ${formatCurrency(maxPrice, currency)}';
}

/// Price line for a Place: its `BudgetTier` and range only when the price is known. An unknown
/// price shows "Chưa rõ giá" because its `BudgetTier` is then an ingestion default, not a fact.
String placePriceLabel(
  BudgetTier? tier,
  int? priceMin,
  int? priceMax,
  String currency,
) {
  if (priceMin == null || priceMax == null) return 'Chưa rõ giá';
  final range = 'Khoảng giá: ${formatPriceRange(priceMin, priceMax, currency)}';
  return tier == null ? range : '${tier.priceLabel} • $range';
}

/// Visit duration, or null when unknown; a defaulted duration reads as a general estimate.
String? placeDurationLabel(int? mins, {bool isEstimate = false}) {
  if (mins == null || mins <= 0) return null;
  return isEstimate ? 'khoảng $mins phút (ước tính chung)' : '$mins phút';
}

/// Shown once on an Itinerary when any stop's start time builds on an estimated duration.
const estimatedDurationNote =
    'Giờ bắt đầu dựa trên thời lượng ước tính chung cho một số điểm dừng.';
