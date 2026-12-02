import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';

/// Honest verification badge (`Đã kiểm chứng` vs `Chưa kiểm chứng`) for `Place`s.
class VerificationStatusPill extends StatelessWidget {
  const VerificationStatusPill({
    super.key,
    required this.status,
  });

  final ReviewVerificationStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isVerified = status == ReviewVerificationStatus.verified;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isVerified
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        isVerified ? 'Đã kiểm chứng' : 'Chưa kiểm chứng',
        style: theme.textTheme.labelSmall?.copyWith(
          color: isVerified
              ? theme.colorScheme.onPrimaryContainer
              : theme.colorScheme.onTertiaryContainer,
        ),
      ),
    );
  }
}

/// UI label for dev seed `Place`s and `Review`s (see coding standards).
const sampleDataLabel = 'Dữ liệu mẫu';

/// Badge marking dev seed data so it is never mistaken for real content.
class SampleDataPill extends StatelessWidget {
  const SampleDataPill({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        sampleDataLabel,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }
}

/// Shared `PlaceSummary` metadata lines (`PlaceType`, `BudgetTier`, duration,
/// price range, review counts, and grounded DB coordinates).
class PlaceSummaryHeaderAndMeta extends StatelessWidget {
  const PlaceSummaryHeaderAndMeta({
    super.key,
    required this.place,
  });

  final PlaceSummary place;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metaParts = <String>[
      place.placeType.displayLabel,
      place.budgetTier.priceLabel,
      if ((place.avgDurationMins ?? 0) > 0) '${place.avgDurationMins} phút',
      if (place.priceMin != null && place.priceMax != null)
        formatPriceRange(place.priceMin!, place.priceMax!, 'VND'),
    ];
    final reviewParts = <String>[
      if ((place.verifiedReviewCount ?? 0) > 0 ||
          (place.unverifiedReviewCount ?? 0) > 0)
        'Review: ${place.verifiedReviewCount} đã kiểm chứng / '
        '${place.unverifiedReviewCount} chưa kiểm chứng',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(place.name, style: theme.textTheme.titleSmall),
            ),
            if (place.isSample) ...[
              const SizedBox(width: 8),
              const SampleDataPill(),
            ],
            const SizedBox(width: 8),
            VerificationStatusPill(status: place.verificationStatus),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          metaParts.join(' • '),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 2),
        Text(
          reviewParts.join(' • '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Shared `PlaceType` + `BudgetTier` filter chips used by `Bản đồ` and `Khám phá`.
class PlaceFilterChipGroups extends StatelessWidget {
  const PlaceFilterChipGroups({
    super.key,
    required this.keyPrefix,
    required this.selectedTypes,
    required this.selectedTiers,
    required this.onToggleType,
    required this.onToggleTier,
    this.typeHeading = 'Loại địa điểm:',
    this.tierHeading = 'Mức giá:',
  });

  final String keyPrefix;
  final Set<PlaceType> selectedTypes;
  final Set<BudgetTier> selectedTiers;
  final void Function(PlaceType type, bool selected) onToggleType;
  final void Function(BudgetTier tier, bool selected) onToggleTier;
  final String typeHeading;
  final String tierHeading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(typeHeading, style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: PlaceType.values.map((type) {
            return FilterChip(
              key: Key('$keyPrefix-type-${type.wireValue}'),
              label: Text(type.displayLabel),
              selected: selectedTypes.contains(type),
              onSelected: (isSelected) => onToggleType(type, isSelected),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Text(tierHeading, style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: BudgetTier.values.map((tier) {
            return FilterChip(
              key: Key('$keyPrefix-tier-${tier.wireValue}'),
              label: Text(tier.displayLabel),
              selected: selectedTiers.contains(tier),
              onSelected: (isSelected) => onToggleTier(tier, isSelected),
            );
          }).toList(),
        ),
      ],
    );
  }
}
