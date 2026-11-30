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

enum BudgetMode {
  saving('saving'),
  comfort('comfort');

  const BudgetMode(this.wireValue);
  final String wireValue;

  static BudgetMode fromWire(String raw) =>
      _parseWireEnum(BudgetMode.values, (m) => m.wireValue, raw, 'BudgetMode');
}

enum BudgetTier {
  saving('saving'),
  moderate('moderate'),
  comfort('comfort');

  const BudgetTier(this.wireValue);
  final String wireValue;

  static BudgetTier fromWire(String raw) =>
      _parseWireEnum(BudgetTier.values, (t) => t.wireValue, raw, 'BudgetTier');
}

enum PlaceType {
  eating('eating'),
  sightseeing('sightseeing'),
  lodging('lodging'),
  cafe('cafe');

  const PlaceType(this.wireValue);
  final String wireValue;

  static PlaceType fromWire(String raw) =>
      _parseWireEnum(PlaceType.values, (t) => t.wireValue, raw, 'PlaceType');
}

class GenerateItineraryRequest {
  const GenerateItineraryRequest({
    required this.destinationId,
    required this.days,
    required this.budgetMode,
    this.preferences = const [],
  });

  final String destinationId;
  final int days;
  final BudgetMode budgetMode;
  final List<String> preferences;

  Map<String, dynamic> toJson() => {
        'destination_id': destinationId,
        'days': days,
        'budget_mode': budgetMode.wireValue,
        'preferences': preferences,
      };
}

class ItineraryItem {
  const ItineraryItem({
    required this.order,
    required this.timeSlot,
    required this.placeId,
    required this.name,
    required this.placeType,
    required this.budgetTier,
    required this.lat,
    required this.lng,
    required this.avgDurationMins,
    required this.estCost,
  });

  final int order;
  final String timeSlot;
  final String placeId;
  final String name;
  final PlaceType placeType;
  final BudgetTier budgetTier;
  final double lat;
  final double lng;
  final int avgDurationMins;
  final int estCost;

  factory ItineraryItem.fromJson(Map<String, dynamic> json) {
    return ItineraryItem(
      order: (json['order'] as num).toInt(),
      timeSlot: json['time_slot'] as String,
      placeId: json['place_id'] as String,
      name: json['name'] as String,
      placeType: PlaceType.fromWire(json['place_type'] as String),
      budgetTier: BudgetTier.fromWire(json['budget_tier'] as String),
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      avgDurationMins: (json['avg_duration_mins'] as num).toInt(),
      estCost: (json['est_cost'] as num).toInt(),
    );
  }
}

class ItineraryDay {
  const ItineraryDay({
    required this.dayNumber,
    required this.dayEstCost,
    required this.items,
  });

  final int dayNumber;
  final int dayEstCost;
  final List<ItineraryItem> items;

  factory ItineraryDay.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>;
    return ItineraryDay(
      dayNumber: (json['day_number'] as num).toInt(),
      dayEstCost: (json['day_est_cost'] as num).toInt(),
      items: rawItems
          .map((item) => ItineraryItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class Itinerary {
  const Itinerary({
    required this.destinationId,
    required this.destinationName,
    required this.daysCount,
    required this.budgetMode,
    required this.preferences,
    required this.currency,
    required this.totalEstCost,
    required this.estCostIsEstimate,
    required this.days,
  });

  final String destinationId;
  final String destinationName;
  final int daysCount;
  final BudgetMode budgetMode;
  final List<String> preferences;
  final String currency;
  final int totalEstCost;
  final bool estCostIsEstimate;
  final List<ItineraryDay> days;

  factory Itinerary.fromJson(Map<String, dynamic> json) {
    final rawPrefs = (json['preferences'] as List<dynamic>?) ?? const [];
    final rawDays = json['days'] as List<dynamic>;
    return Itinerary(
      destinationId: json['destination_id'] as String,
      destinationName: json['destination_name'] as String,
      daysCount: (json['days_count'] as num).toInt(),
      budgetMode: BudgetMode.fromWire(json['budget_mode'] as String),
      preferences: rawPrefs.map((pref) => pref as String).toList(),
      currency: json['currency'] as String,
      totalEstCost: (json['total_est_cost'] as num).toInt(),
      estCostIsEstimate: json['est_cost_is_estimate'] as bool? ?? true,
      days: rawDays
          .map((day) => ItineraryDay.fromJson(day as Map<String, dynamic>))
          .toList(),
    );
  }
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
