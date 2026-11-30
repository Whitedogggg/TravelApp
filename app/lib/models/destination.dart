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

  String get displayLabel => name == province ? name : '$name ($province)';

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
