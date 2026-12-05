import 'package:travelapp/models/itinerary.dart';

/// Compact identity for cross-tab `Place` targeting (e.g. `Khám phá` -> `Video`).
class PlaceTarget {
  const PlaceTarget({
    required this.placeId,
    required this.placeName,
    this.place,
  });

  final String placeId;
  final String placeName;
  final PlaceSummary? place;
}

class DestinationSummary {
  const DestinationSummary({
    required this.destinationId,
    required this.name,
    required this.province,
    required this.placeCount,
    required this.verifiedReviewCount,
    required this.unverifiedReviewCount,
    this.maxDays = maxItineraryDays,
  });

  /// Server bound on requested days; also the fallback when a server omits `max_days`.
  static const int maxItineraryDays = 14;

  final String destinationId;
  final String name;
  final String province;
  final int placeCount;
  final int verifiedReviewCount;
  final int unverifiedReviewCount;

  /// Most days an `Itinerary` here can fill without repeating a `Place`.
  final int maxDays;

  String get displayLabel =>
      '$name ($placeCount địa điểm • $verifiedReviewCount/${verifiedReviewCount + unverifiedReviewCount} kiểm chứng)';

  factory DestinationSummary.fromJson(Map<String, dynamic> json) {
    return DestinationSummary(
      destinationId: json['destination_id'] as String,
      name: json['name'] as String,
      province: json['province'] as String,
      placeCount: (json['place_count'] as num).toInt(),
      verifiedReviewCount: (json['verified_review_count'] as num).toInt(),
      unverifiedReviewCount: (json['unverified_review_count'] as num).toInt(),
      maxDays: (json['max_days'] as num?)?.toInt() ?? maxItineraryDays,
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
    this.durationIsEstimate = false,
    required this.lat,
    required this.lng,
    required this.verifiedReviewCount,
    required this.unverifiedReviewCount,
    required this.verificationStatus,
    this.isSample = false,
  });

  final String placeId;
  final String name;
  final PlaceType placeType;
  final BudgetTier budgetTier;
  // Nullable: a `Place` built from a `Review` feed item may not know these.
  final int? estCost;
  final int? priceMin;
  final int? priceMax;
  final int? avgDurationMins;
  final bool durationIsEstimate;
  final double lat;
  final double lng;
  final int? verifiedReviewCount;
  final int? unverifiedReviewCount;
  final ReviewVerificationStatus verificationStatus;
  final bool isSample;

  factory PlaceSummary.fromItineraryItem(ItineraryItem item) {
    final reviewStatus = item.reviewSummary?.verificationStatus ??
        ReviewVerificationStatus.unverified;
    final chunkCount = item.reviewSummary?.chunkCount ?? 0;
    return PlaceSummary(
      placeId: item.placeId,
      name: item.name,
      placeType: item.placeType,
      budgetTier: item.budgetTier,
      estCost: item.estCost,
      priceMin: item.priceMin,
      priceMax: item.priceMax,
      avgDurationMins: item.avgDurationMins,
      durationIsEstimate: item.durationIsEstimate,
      lat: item.lat,
      lng: item.lng,
      verifiedReviewCount:
          reviewStatus == ReviewVerificationStatus.verified ? chunkCount : 0,
      unverifiedReviewCount:
          reviewStatus == ReviewVerificationStatus.unverified ? chunkCount : 0,
      verificationStatus: reviewStatus,
      isSample: item.isSample,
    );
  }

  factory PlaceSummary.fromJson(Map<String, dynamic> json) {
    final estCost = (json['est_cost'] as num?)?.toInt();
    return PlaceSummary(
      placeId: json['place_id'] as String,
      name: json['name'] as String,
      placeType: PlaceType.fromWire(json['place_type'] as String),
      budgetTier: BudgetTier.fromWire(json['budget_tier'] as String),
      estCost: estCost,
      priceMin: (json['price_min'] as num?)?.toInt() ?? estCost,
      priceMax: (json['price_max'] as num?)?.toInt() ?? estCost,
      avgDurationMins: (json['avg_duration_mins'] as num).toInt(),
      durationIsEstimate: json['duration_is_estimate'] as bool? ?? false,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      verifiedReviewCount: (json['verified_review_count'] as num).toInt(),
      unverifiedReviewCount: (json['unverified_review_count'] as num).toInt(),
      verificationStatus: ReviewVerificationStatus.fromWire(
        json['verification_status'] as String,
      ),
      isSample: json['is_sample'] as bool? ?? false,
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
