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
    this.isSample = false,
    this.thumbnailUrl,
    this.caption,
    this.curatorNote,
    this.embedId,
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

  /// Dev seed data ("Dữ liệu mẫu"): its source link is fake, so link actions are hidden.
  final bool isSample;

  /// oEmbed thumbnail of a curated TikTok Review.
  final String? thumbnailUrl;

  /// The creator's own caption (their words, not TravelApp's).
  final String? caption;

  /// Shown as "Ghi chú của TravelApp", always next to the original link (ADR-0006).
  final String? curatorNote;

  /// TikTok video id played through the official Embed Player (ADR-0006).
  final String? embedId;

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

    // Facts come from [fallbackPlace] only when it is this same Place, never borrowed from
    // another one; fields the feed does not carry stay null instead of placeholder values.
    final same = fallbackPlace?.placeId == resolvedId ? fallbackPlace : null;
    return PlaceSummary(
      placeId: resolvedId,
      name: resolvedName,
      placeType: placeType ?? same?.placeType ?? PlaceType.sightseeing,
      // Only displayed next to a known price (see placePriceLabel).
      budgetTier: budgetTier ?? same?.budgetTier ?? BudgetTier.moderate,
      estCost: estCost ?? same?.estCost,
      priceMin: same?.priceMin,
      priceMax: same?.priceMax,
      avgDurationMins: same?.avgDurationMins,
      durationIsEstimate: same?.durationIsEstimate ?? false,
      lat: resolvedLat,
      lng: resolvedLng,
      verifiedReviewCount: same?.verifiedReviewCount,
      unverifiedReviewCount: same?.unverifiedReviewCount,
      verificationStatus: verificationStatus,
      isSample: isSample || (same?.isSample ?? false),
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
      isSample: json['is_sample'] as bool? ?? false,
      thumbnailUrl: json['thumbnail_url'] as String?,
      caption: json['caption'] as String?,
      curatorNote: json['curator_note'] as String?,
      embedId: json['embed_id'] as String?,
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
