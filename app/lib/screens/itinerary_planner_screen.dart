import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/screens/saved_itineraries_screen.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';
import 'package:travelapp/widgets/itinerary_route_map.dart';
import 'package:travelapp/widgets/review_video_feed.dart';

class ItineraryPlannerScreen extends StatefulWidget {
  const ItineraryPlannerScreen({
    super.key,
    required this.apiClient,
    this.reviewsApiClient,
    this.destinationsApiClient,
    this.videoControllerFactory,
    this.snapshotStore,
  });

  final ItineraryApiClient apiClient;
  final PlaceReviewsApiClient? reviewsApiClient;
  final DestinationsApiClient? destinationsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final ItinerarySnapshotStore? snapshotStore;

  @override
  State<ItineraryPlannerScreen> createState() => _ItineraryPlannerScreenState();
}

class _ItineraryPlannerScreenState extends State<ItineraryPlannerScreen> {
  static const List<DestinationSummary> _defaultDestinations = [
    DestinationSummary(
      destinationId: 'da-lat',
      name: 'Đà Lạt',
      province: 'Lâm Đồng',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'ha-noi',
      name: 'Hà Nội',
      province: 'Hà Nội',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'sa-pa',
      name: 'Sa Pa',
      province: 'Lào Cai',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'hue',
      name: 'Huế',
      province: 'Thừa Thiên Huế',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'da-nang',
      name: 'Đà Nẵng',
      province: 'Đà Nẵng',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'hoi-an',
      name: 'Hội An',
      province: 'Quảng Nam',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'nha-trang',
      name: 'Nha Trang',
      province: 'Khánh Hòa',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'ho-chi-minh',
      name: 'TP. Hồ Chí Minh',
      province: 'TP. Hồ Chí Minh',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
    DestinationSummary(
      destinationId: 'phu-quoc',
      name: 'Phú Quốc',
      province: 'Kiên Giang',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    ),
  ];

  List<DestinationSummary> _destinations = _defaultDestinations;

  @override
  void initState() {
    super.initState();
    _loadDestinations();
  }

  Future<void> _loadDestinations() async {
    final client = widget.destinationsApiClient ??
        (widget.apiClient is DestinationsApiClient
            ? widget.apiClient as DestinationsApiClient
            : null);
    if (client == null) {
      return;
    }

    try {
      final page = await client.fetchDestinations(offset: 0, limit: 20);
      if (!mounted || page.items.isEmpty) {
        return;
      }
      setState(() {
        _destinations = page.items;
        final hasSelected = page.items
            .any((item) => item.destinationId == _selectedDestinationId);
        if (!hasSelected) {
          _selectedDestinationId = page.items.first.destinationId;
        }
      });
    } catch (_) {
      // Keep default Vietnam-wide Destination fallback list when offline.
    }
  }

  static const Map<String, String> _preferenceOptions = {
    'good_food': 'Đồ ăn ngon',
    'nice_views': 'Cảnh đẹp',
    'rest': 'Nghỉ ngơi',
    'less_travel': 'Ít di chuyển',
    'lodging_quality': 'Lưu trú chất lượng',
    'total_comfort': 'Thoải mái tổng thể',
  };

  static const List<(double?, String)> _radiusOptions = [
    (null, 'Toàn bộ'),
    (3.0, '3 km'),
    (5.0, '5 km'),
    (10.0, '10 km'),
    (20.0, '20 km'),
  ];

  static const Map<PlaceType, String> _placeTypeLabels = {
    PlaceType.eating: 'Ăn uống',
    PlaceType.sightseeing: 'Tham quan',
    PlaceType.cafe: 'Cà phê',
    PlaceType.lodging: 'Lưu trú',
  };

  String _selectedDestinationId = 'da-lat';
  int _selectedDays = 2;
  BudgetMode _selectedBudgetMode = BudgetMode.saving;
  final Set<String> _selectedPreferences = {'good_food'};
  double? _selectedRadiusKm;
  final Set<PlaceType> _selectedPlaceTypes = {};
  final Set<BudgetTier> _selectedBudgetTiers = {};

  bool _isLoading = false;
  String? _errorMessage;
  Itinerary? _itinerary;
  SavedItinerarySnapshot? _reopenedSnapshot;
  int _savedCount = 0;
  ItinerarySnapshotStore? _fallbackSnapshotStore;

  ItinerarySnapshotStore get _snapshotStore =>
      widget.snapshotStore ??
      (_fallbackSnapshotStore ??= SharedPreferencesItinerarySnapshotStore());

  @override
  void initState() {
    super.initState();
    _refreshSavedCount();
  }

  Future<void> _refreshSavedCount() async {
    try {
      final snapshots = await _snapshotStore.listSnapshots();
      if (!mounted) return;
      setState(() {
        _savedCount = snapshots.length;
      });
    } on MissingPluginException {
      // Widget tests without SharedPreferences mock or custom store keep count 0.
    } catch (_) {
      // Non-fatal: planner remains usable even if local count cannot be preloaded.
    }
  }

  Future<void> _saveCurrentItineraryOffline() async {
    final current = _itinerary;
    if (current == null) return;
    await _snapshotStore.saveSnapshot(current);
    await _refreshSavedCount();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã lưu snapshot Itinerary offline trên thiết bị.'),
      ),
    );
  }

  Future<void> _openSavedItineraries() async {
    final selected = await Navigator.of(context).push<SavedItinerarySnapshot>(
      MaterialPageRoute<SavedItinerarySnapshot>(
        builder: (_) => SavedItinerariesScreen(snapshotStore: _snapshotStore),
      ),
    );
    await _refreshSavedCount();
    if (!mounted || selected == null) return;
    setState(() {
      _itinerary = selected.itinerary;
      _reopenedSnapshot = selected;
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.apiClient.generateItinerary(
        GenerateItineraryRequest(
          destinationId: _selectedDestinationId,
          days: _selectedDays,
          budgetMode: _selectedBudgetMode,
          preferences: _selectedPreferences.toList()..sort(),
          radiusKm: _selectedRadiusKm,
          placeTypes: _selectedPlaceTypes.toList(),
          budgetTiers: _selectedBudgetTiers.toList(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _itinerary = result;
        _reopenedSnapshot = null;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('TravelApp'),
        actions: [
          TextButton.icon(
            onPressed: _openSavedItineraries,
            icon: const Icon(Icons.bookmarks_outlined),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Đã lưu'),
                if (_savedCount > 0) ...[
                  const SizedBox(width: 4),
                  Text('($_savedCount)'),
                ],
              ],
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildInputCard(context),
            const SizedBox(height: 16),
            if (_isLoading) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              const Text('Đang tạo Itinerary từ dữ liệu Place đã kiểm chứng...'),
            ],
            if (_errorMessage != null) _buildErrorBanner(context, _errorMessage!),
            if (_itinerary != null) _buildItineraryView(context, _itinerary!),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard(BuildContext context) {
    final modeHelper = _selectedBudgetMode == BudgetMode.saving
        ? 'Ưu tiên quán bình dân, vé rẻ/miễn phí, lưu trú saving/moderate và di chuyển gọn.'
        : 'Ưu tiên tiện nghi, nghỉ ngơi, chất lượng trải nghiệm và di chuyển xe riêng/taxi.';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lập Itinerary tự túc',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedDestinationId,
              decoration: const InputDecoration(
                labelText: 'Destination',
                border: OutlineInputBorder(),
              ),
              items: _destinations
                  .map(
                    (dest) => DropdownMenuItem(
                      value: dest.destinationId,
                      child: Text(dest.displayLabel),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedDestinationId = value);
                }
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Số ngày:'),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: _selectedDays,
                  items: List.generate(
                    14,
                    (idx) => DropdownMenuItem(
                      value: idx + 1,
                      child: Text('${idx + 1} ngày'),
                    ),
                  ),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedDays = value);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Trục ngân sách (BudgetMode):'),
            const SizedBox(height: 6),
            SegmentedButton<BudgetMode>(
              segments: const [
                ButtonSegment<BudgetMode>(
                  value: BudgetMode.saving,
                  label: Text('Tiết kiệm (saving)'),
                ),
                ButtonSegment<BudgetMode>(
                  value: BudgetMode.comfort,
                  label: Text('Thoải mái (comfort)'),
                ),
              ],
              selected: {_selectedBudgetMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _selectedBudgetMode = selection.first);
                }
              },
            ),
            const SizedBox(height: 6),
            Text(
              modeHelper,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            const Text('Sở thích tách biệt (preferences):'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _preferenceOptions.entries.map((entry) {
                final selected = _selectedPreferences.contains(entry.key);
                return FilterChip(
                  label: Text(entry.value),
                  selected: selected,
                  onSelected: (isSelected) {
                    setState(() {
                      if (isSelected) {
                        _selectedPreferences.add(entry.key);
                      } else {
                        _selectedPreferences.remove(entry.key);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Bộ lọc PostGIS nâng cao (tuỳ chọn)'),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Bán kính quanh trung tâm Destination:'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: _radiusOptions.map((entry) {
                          return ChoiceChip(
                            label: Text(entry.$2),
                            selected: _selectedRadiusKm == entry.$1,
                            onSelected: (_) {
                              setState(() => _selectedRadiusKm = entry.$1);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      const Text('Loại Place:'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: _placeTypeLabels.entries.map((entry) {
                          final selected =
                              _selectedPlaceTypes.contains(entry.key);
                          return FilterChip(
                            label: Text(entry.value),
                            selected: selected,
                            onSelected: (isSelected) {
                              setState(() {
                                if (isSelected) {
                                  _selectedPlaceTypes.add(entry.key);
                                } else {
                                  _selectedPlaceTypes.remove(entry.key);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      const Text('BudgetTier của Place (tách biệt BudgetMode):'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: BudgetTier.values.map((tier) {
                          final selected = _selectedBudgetTiers.contains(tier);
                          return FilterChip(
                            label: Text('Tier: ${tier.wireValue}'),
                            selected: selected,
                            onSelected: (isSelected) {
                              setState(() {
                                if (isSelected) {
                                  _selectedBudgetTiers.add(tier);
                                } else {
                                  _selectedBudgetTiers.remove(tier);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isLoading ? null : _submit,
                child: const Text('Tạo Itinerary'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
        ),
      ),
    );
  }

  Widget _buildBreakdownChips(
    BuildContext context,
    CostBreakdown breakdown,
    String currency,
  ) {
    final entries = [
      ('Ăn uống', breakdown.food),
      ('Vé', breakdown.tickets),
      ('Di chuyển', breakdown.movement),
      ('Lưu trú', breakdown.lodging),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: entries
          .map(
            (entry) => Chip(
              visualDensity: VisualDensity.compact,
              label: Text('${entry.$1}: ${formatCurrency(entry.$2, currency)}'),
            ),
          )
          .toList(),
    );
  }

  Widget _buildOfflineScopeBanner(
    BuildContext context,
    SavedItinerarySnapshot snapshot,
  ) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.offline_pin_outlined,
              color: theme.colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Đang xem snapshot offline (lưu lúc ${formatSnapshotTimestamp(snapshot.savedAt)})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Itinerary đã lưu mở trực tiếp không gọi AI/tạo lại; BudgetMode, chi phí ước tính và tóm tắt Review được giữ nguyên. '
                    'Phạm vi offline chỉ giới hạn trong Itinerary đã lưu (link video/MXH và dữ liệu trực tiếp cần mạng; không đồng bộ máy chủ trong MVP).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItineraryView(BuildContext context, Itinerary itinerary) {
    final reopened = _reopenedSnapshot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (reopened != null) _buildOfflineScopeBanner(context, reopened),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '${itinerary.destinationName} • ${itinerary.daysCount} ngày',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _saveCurrentItineraryOffline,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: const Text('Lưu offline'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'BudgetMode: ${itinerary.budgetMode.wireValue} • '
                  'Tổng dự kiến: ${formatCurrency(itinerary.totalEstCost, itinerary.currency)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  itinerary.budgetMode == BudgetMode.saving
                      ? 'Chế độ tiết kiệm: ưu tiên ăn/ở/vé hợp lý và di chuyển gọn.'
                      : 'Chế độ thoải mái: ưu tiên nghỉ ngơi, tiện nghi và di chuyển xe riêng/taxi.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                _buildBreakdownChips(
                  context,
                  itinerary.costBreakdown,
                  itinerary.currency,
                ),
                if (itinerary.estCostIsEstimate)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      itinerary.costLabel,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                if (itinerary.sourceQualityNote != null &&
                    itinerary.sourceQualityNote!.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .tertiaryContainer
                          .withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: Theme.of(context)
                              .colorScheme
                              .onTertiaryContainer,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            itinerary.sourceQualityNote!,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onTertiaryContainer,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ItineraryRouteMap(itinerary: itinerary),
        const SizedBox(height: 12),
        for (final day in itinerary.days) _buildDayCard(context, day, itinerary.currency),
      ],
    );
  }

  Widget _buildDayCard(BuildContext context, ItineraryDay day, String currency) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Ngày ${day.dayNumber}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  'Ước tính: ${formatCurrency(day.dayEstCost, currency)}',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 6),
            _buildBreakdownChips(context, day.costBreakdown, currency),
            const Divider(),
            for (final item in day.items) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text('${item.order}')),
                title: Text(item.name),
                subtitle: Text(
                  '${item.timeSlot} • ${item.placeType.wireValue} • '
                  'Mức giá Place: ${item.budgetTier.wireValue}\n'
                  'Khoảng giá: ${formatPriceRange(item.priceMin, item.priceMax, currency)} • '
                  '${item.avgDurationMins} phút\n'
                  '(${item.lat.toStringAsFixed(4)}, ${item.lng.toStringAsFixed(4)})'
                  '${item.distanceFromPrevKm != null ? ' • Cách Place trước: ${item.distanceFromPrevKm!.toStringAsFixed(2)} km' : ''}'
                  '${item.clusterId != null ? ' • Cụm ${item.clusterId}' : ''}'
                  '${item.movementEstCost > 0 ? '\nDi chuyển (${item.movementMode.wireValue}): +${formatCurrency(item.movementEstCost, currency)}' : ''}',
                ),
                trailing: Text(formatCurrency(item.estCost, currency)),
              ),
              _buildReviewEvidenceSection(context, item),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  void _openReviewVideoFeed(BuildContext context, ItineraryItem item) {
    final reviewsClient = widget.reviewsApiClient ??
        (widget.apiClient is PlaceReviewsApiClient
            ? widget.apiClient as PlaceReviewsApiClient
            : HttpItineraryApiClient());

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Video Review • ${item.name}')),
          body: ReviewVideoFeed(
            placeId: item.placeId,
            placeName: item.name,
            reviewsApiClient: reviewsClient,
            controllerFactory: widget.videoControllerFactory,
          ),
        ),
      ),
    );
  }

  Widget _buildReviewEvidenceSection(
    BuildContext context,
    ItineraryItem item,
  ) {
    final review = item.reviewSummary;
    final theme = Theme.of(context);
    if (review == null) {
      return Padding(
        padding: const EdgeInsets.only(left: 56, bottom: 4),
        child: Text(
          'Chưa có Review từ nguồn dữ liệu cho Place này.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final isUnverified =
        review.verificationStatus == ReviewVerificationStatus.unverified;

    return Container(
      margin: const EdgeInsets.only(left: 56, bottom: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Review (${review.chunkCount} đoạn Review)',
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(width: 8),
              if (isUnverified)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Chưa kiểm chứng',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(review.summary, style: theme.textTheme.bodySmall),
          for (final section in [
            ('Món nổi bật', review.highlightedFoods, ', '),
            ('Tip chi phí', review.costTips, ' • '),
            ('Trải nghiệm', review.experienceNotes, ' • '),
          ])
            if (section.$2.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                '${section.$1}: ${section.$2.join(section.$3)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          const SizedBox(height: 4),
          for (final source in review.sources)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: source.sourceUrl));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đã sao chép link nguồn: ${source.sourceUrl}')),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  'Nguồn: ${source.attribution} — ${source.sourceUrl}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _openReviewVideoFeed(context, item),
            icon: const Icon(Icons.play_circle_outline, size: 18),
            label: const Text('Xem Video Review'),
          ),
        ],
      ),
    );
  }
}
