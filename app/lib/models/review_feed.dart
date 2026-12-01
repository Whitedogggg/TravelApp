import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';

class ReviewFeedItem {
  const ReviewFeedItem({
    required this.reviewId,
    required this.sourceUrl,
    this.videoStreamUrl,
    required this.attribution,
    required this.verificationStatus,
    required this.cleanedSummary,
    required this.highlightedFoods,
    required this.costTips,
    this.experienceNotes = const [],
    this.placeId,
    this.placeName,
    this.placeType,
    this.budgetTier,
    this.estCost,
    this.lat,
    this.lng,
  });

  final String reviewId;
  final String sourceUrl;
  final String? videoStreamUrl;
  final String attribution;
  final ReviewVerificationStatus verificationStatus;
  final String cleanedSummary;
  final List<String> highlightedFoods;
  final List<String> costTips;
  final List<String> experienceNotes;
  final String? placeId;
  final String? placeName;
  final PlaceType? placeType;
  final BudgetTier? budgetTier;
  final int? estCost;
  final double? lat;
  final double? lng;

  /// Resolves a grounded [PlaceSummary] from this feed item's metadata or
  /// [fallbackPlace]. Returns `null` if identity or DB coordinates are absent.
  PlaceSummary? resolvePlaceSummary({
    PlaceSummary? fallbackPlace,
    String? fallbackPlaceId,
    String? fallbackPlaceName,
  }) {
    final resolvedId = placeId ?? fallbackPlace?.placeId ?? fallbackPlaceId;
    final resolvedName = placeName ?? fallbackPlace?.name ?? fallbackPlaceName;
    final resolvedLat = lat ?? fallbackPlace?.lat;
    final resolvedLng = lng ?? fallbackPlace?.lng;
    if (resolvedId == null ||
        resolvedName == null ||
        resolvedLat == null ||
        resolvedLng == null) {
      return null;
    }

    final resolvedCost = estCost ?? fallbackPlace?.estCost ?? 0;
    return PlaceSummary(
      placeId: resolvedId,
      name: resolvedName,
      placeType: placeType ?? fallbackPlace?.placeType ?? PlaceType.sightseeing,
      budgetTier: budgetTier ?? fallbackPlace?.budgetTier ?? BudgetTier.saving,
      estCost: resolvedCost,
      priceMin: fallbackPlace?.priceMin ?? resolvedCost,
      priceMax: fallbackPlace?.priceMax ?? resolvedCost,
      avgDurationMins: fallbackPlace?.avgDurationMins ?? 45,
      lat: resolvedLat,
      lng: resolvedLng,
      verifiedReviewCount: fallbackPlace?.verifiedReviewCount ??
          (verificationStatus == ReviewVerificationStatus.verified ? 1 : 0),
      unverifiedReviewCount: fallbackPlace?.unverifiedReviewCount ??
          (verificationStatus == ReviewVerificationStatus.unverified ? 1 : 0),
      verificationStatus: verificationStatus,
    );
  }

  factory ReviewFeedItem.fromJson(Map<String, dynamic> json) {
    List<String> parseStrings(String key) =>
        ((json[key] as List<dynamic>?) ?? const [])
            .map((entry) => entry as String)
            .toList();

    final rawPlaceType = json['place_type'] as String?;
    final rawBudgetTier = json['budget_tier'] as String?;

    return ReviewFeedItem(
      reviewId: json['review_id'] as String,
      sourceUrl: json['source_url'] as String,
      videoStreamUrl: json['video_stream_url'] as String?,
      attribution: json['attribution'] as String,
      verificationStatus: ReviewVerificationStatus.fromWire(
        json['verification_status'] as String,
      ),
      cleanedSummary: json['cleaned_summary'] as String? ?? '',
      highlightedFoods: parseStrings('highlighted_foods'),
      costTips: parseStrings('cost_tips'),
      experienceNotes: parseStrings('experience_notes'),
      placeId: json['place_id'] as String?,
      placeName: json['place_name'] as String?,
      placeType:
          rawPlaceType != null ? PlaceType.fromWire(rawPlaceType) : null,
      budgetTier:
          rawBudgetTier != null ? BudgetTier.fromWire(rawBudgetTier) : null,
      estCost: (json['est_cost'] as num?)?.toInt(),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
    );
  }
}

class PlaceReviewsPage {
  const PlaceReviewsPage({
    required this.placeId,
    required this.totalCount,
    required this.hasMore,
    required this.requiresNetwork,
    required this.items,
  });

  final String placeId;
  final int totalCount;
  final bool hasMore;
  final bool requiresNetwork;
  final List<ReviewFeedItem> items;

  factory PlaceReviewsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    return PlaceReviewsPage(
      placeId: json['place_id'] as String,
      totalCount: (json['total_count'] as num).toInt(),
      hasMore: json['has_more'] as bool? ?? false,
      requiresNetwork: json['requires_network'] as bool? ?? true,
      items: rawItems
          .map((item) => ReviewFeedItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class DestinationReviewsPage {
  const DestinationReviewsPage({
    required this.destinationId,
    required this.totalCount,
    required this.hasMore,
    required this.requiresNetwork,
    required this.items,
  });

  final String destinationId;
  final int totalCount;
  final bool hasMore;
  final bool requiresNetwork;
  final List<ReviewFeedItem> items;

  factory DestinationReviewsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    return DestinationReviewsPage(
      destinationId: json['destination_id'] as String,
      totalCount: (json['total_count'] as num).toInt(),
      hasMore: json['has_more'] as bool? ?? false,
      requiresNetwork: json['requires_network'] as bool? ?? true,
      items: rawItems
          .map((item) => ReviewFeedItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
