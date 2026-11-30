import 'package:travelapp/models/itinerary.dart';

class ReviewFeedItem {
  const ReviewFeedItem({
    required this.reviewId,
    required this.sourceUrl,
    required this.attribution,
    required this.verificationStatus,
    required this.cleanedSummary,
    required this.highlightedFoods,
    required this.costTips,
  });

  final String reviewId;
  final String sourceUrl;
  final String attribution;
  final ReviewVerificationStatus verificationStatus;
  final String cleanedSummary;
  final List<String> highlightedFoods;
  final List<String> costTips;

  factory ReviewFeedItem.fromJson(Map<String, dynamic> json) {
    List<String> parseStrings(String key) =>
        ((json[key] as List<dynamic>?) ?? const [])
            .map((entry) => entry as String)
            .toList();

    return ReviewFeedItem(
      reviewId: json['review_id'] as String,
      sourceUrl: json['source_url'] as String,
      attribution: json['attribution'] as String,
      verificationStatus: ReviewVerificationStatus.fromWire(
        json['verification_status'] as String,
      ),
      cleanedSummary: json['cleaned_summary'] as String? ?? '',
      highlightedFoods: parseStrings('highlighted_foods'),
      costTips: parseStrings('cost_tips'),
    );
  }
}

class PlaceReviewsPage {
  const PlaceReviewsPage({
    required this.placeId,
    required this.offset,
    required this.limit,
    required this.totalCount,
    required this.hasMore,
    required this.requiresNetwork,
    required this.items,
  });

  final String placeId;
  final int offset;
  final int limit;
  final int totalCount;
  final bool hasMore;
  final bool requiresNetwork;
  final List<ReviewFeedItem> items;

  factory PlaceReviewsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    return PlaceReviewsPage(
      placeId: json['place_id'] as String,
      offset: (json['offset'] as num).toInt(),
      limit: (json['limit'] as num).toInt(),
      totalCount: (json['total_count'] as num).toInt(),
      hasMore: json['has_more'] as bool? ?? false,
      requiresNetwork: json['requires_network'] as bool? ?? true,
      items: rawItems
          .map((item) => ReviewFeedItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
