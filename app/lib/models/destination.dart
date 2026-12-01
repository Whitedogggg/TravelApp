import 'package:travelapp/models/itinerary.dart';

/// Compact identity for cross-tab `Place` targeting (e.g. `Khám phá` -> `Video`).
class PlaceTarget {
  const PlaceTarget({
    required this.placeId,
    required this.placeName,
  });

  final String placeId;
  final String placeName;
}

class DestinationSummary {
  const DestinationSummary({
    required this.destinationId,
    required this.name,
    required this.province,
    required this.placeCount,
    required this.verifiedReviewCount,
    required this.unverifiedReviewCount,
  });

  final String destinationId;
  final String name;
  final String province;
  final int placeCount;
  final int verifiedReviewCount;
  final int unverifiedReviewCount;

  String get displayLabel =>
      '$name ($placeCount Place • $verifiedReviewCount/${verifiedReviewCount + unverifiedReviewCount} kiểm chứng)';

  factory DestinationSummary.fromJson(Map<String, dynamic> json) {
    return DestinationSummary(
      destinationId: json['destination_id'] as String,
      name: json['name'] as String,
      province: json['province'] as String,
      placeCount: (json['place_count'] as num).toInt(),
      verifiedReviewCount: (json['verified_review_count'] as num).toInt(),
      unverifiedReviewCount: (json['unverified_review_count'] as num).toInt(),
    );
  }
}

class DestinationsPage {
  const DestinationsPage({
    required this.offset,
    required this.limit,
    required this.totalCount,
    required this.hasMore,
    required this.items,
  });

  final int offset;
  final int limit;
  final int totalCount;
  final bool hasMore;
  final List<DestinationSummary> items;

  factory DestinationsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    return DestinationsPage(
      offset: (json['offset'] as num).toInt(),
      limit: (json['limit'] as num).toInt(),
      totalCount: (json['total_count'] as num).toInt(),
      hasMore: json['has_more'] as bool,
      items: rawItems
          .map(
            (entry) =>
                DestinationSummary.fromJson(entry as Map<String, dynamic>),
          )
          .toList(),
    );
  }
}

class PlaceSummary {
  const PlaceSummary({
    required this.placeId,
    required this.name,
    required this.placeType,
    required this.budgetTier,
    required this.estCost,
    required this.priceMin,
    required this.priceMax,
    required this.avgDurationMins,
    required this.lat,
    required this.lng,
    required this.verifiedReviewCount,
    required this.unverifiedReviewCount,
    required this.verificationStatus,
  });

  final String placeId;
  final String name;
  final PlaceType placeType;
  final BudgetTier budgetTier;
  final int estCost;
  final int priceMin;
  final int priceMax;
  final int avgDurationMins;
  final double lat;
  final double lng;
  final int verifiedReviewCount;
  final int unverifiedReviewCount;
  final ReviewVerificationStatus verificationStatus;

  factory PlaceSummary.fromJson(Map<String, dynamic> json) {
    final estCost = (json['est_cost'] as num).toInt();
    return PlaceSummary(
      placeId: json['place_id'] as String,
      name: json['name'] as String,
      placeType: PlaceType.fromWire(json['place_type'] as String),
      budgetTier: BudgetTier.fromWire(json['budget_tier'] as String),
      estCost: estCost,
      priceMin: (json['price_min'] as num?)?.toInt() ?? estCost,
      priceMax: (json['price_max'] as num?)?.toInt() ?? estCost,
      avgDurationMins: (json['avg_duration_mins'] as num).toInt(),
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      verifiedReviewCount: (json['verified_review_count'] as num).toInt(),
      unverifiedReviewCount: (json['unverified_review_count'] as num).toInt(),
      verificationStatus: ReviewVerificationStatus.fromWire(
        json['verification_status'] as String,
      ),
    );
  }
}

class PlacesPage {
  const PlacesPage({
    required this.destinationId,
    required this.offset,
    required this.limit,
    required this.totalCount,
    required this.hasMore,
    this.sourceQualityNote,
    required this.items,
  });

  final String destinationId;
  final int offset;
  final int limit;
  final int totalCount;
  final bool hasMore;
  final String? sourceQualityNote;
  final List<PlaceSummary> items;

  factory PlacesPage.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    return PlacesPage(
      destinationId: json['destination_id'] as String,
      offset: (json['offset'] as num).toInt(),
      limit: (json['limit'] as num).toInt(),
      totalCount: (json['total_count'] as num).toInt(),
      hasMore: json['has_more'] as bool,
      sourceQualityNote: json['source_quality_note'] as String?,
      items: rawItems
          .map((entry) => PlaceSummary.fromJson(entry as Map<String, dynamic>))
          .toList(),
    );
  }
}
