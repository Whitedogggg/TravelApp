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
import 'package:travelapp/widgets/source_link_helper.dart';

class ItineraryPlannerScreen extends StatefulWidget {
  const ItineraryPlannerScreen({
    super.key,
    required this.apiClient,
    this.reviewsApiClient,
    this.destinationsApiClient,
    this.videoControllerFactory,
    this.snapshotStore,
    this.showSavedActionInAppBar = true,
    this.embeddedInShell = false,
    this.externalSnapshot,
    this.externalDestinationId,
    this.onItineraryChanged,
    this.onDestinationChanged,
    this.onDestinationsLoaded,
    this.onSnapshotsChanged,
  });

  static const List<DestinationSummary> defaultDestinations = [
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

  final ItineraryApiClient apiClient;
  final PlaceReviewsApiClient? reviewsApiClient;
  final DestinationsApiClient? destinationsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final ItinerarySnapshotStore? snapshotStore;
  final bool showSavedActionInAppBar;
  final bool embeddedInShell;
  final SavedItinerarySnapshot? externalSnapshot;
  final String? externalDestinationId;
  final ValueChanged<Itinerary?>? onItineraryChanged;
  final ValueChanged<String>? onDestinationChanged;
  final ValueChanged<List<DestinationSummary>>? onDestinationsLoaded;
  final VoidCallback? onSnapshotsChanged;

  @override
  State<ItineraryPlannerScreen> createState() => _ItineraryPlannerScreenState();
}

class _ItineraryPlannerScreenState extends State<ItineraryPlannerScreen> {
  List<DestinationSummary> _destinations =
      ItineraryPlannerScreen.defaultDestinations;
  int _destinationsNextOffset = 0;
  int _destinationsPageLimit = 20;
  int _destinationsTotalCount = 0;
  bool _destinationsHasMore = false;
  bool _isLoadingMoreDestinations = false;

  DestinationsApiClient? get _destinationsClient =>
      widget.destinationsApiClient ??
      (widget.apiClient is DestinationsApiClient
          ? widget.apiClient as DestinationsApiClient
          : null);

  Future<void> _loadDestinations() async {
    final client = _destinationsClient;
    if (client == null) {
      return;
    }

    try {
      final page = await client.fetchDestinations(
        offset: 0,
        limit: _destinationsPageLimit,
      );
      if (!mounted || page.items.isEmpty) {
        return;
      }
      setState(() {
        _destinations = page.items;
        _destinationsTotalCount = page.totalCount;
        _destinationsHasMore = page.hasMore;
        _destinationsNextOffset = page.offset + page.items.length;
        _destinationsPageLimit = page.limit;
        final hasSelected = page.items
            .any((item) => item.destinationId == _selectedDestinationId);
        if (!hasSelected) {
          _selectedDestinationId = page.items.first.destinationId;
        }
      });
      widget.onDestinationsLoaded?.call(_destinations);
      widget.onDestinationChanged?.call(_selectedDestinationId);
    } catch (_) {
      // Keep default Vietnam-wide Destination fallback list when offline.
    }
  }

  Future<void> _loadMoreDestinations() async {
    final client = _destinationsClient;
    if (client == null || _isLoadingMoreDestinations || !_destinationsHasMore) {
      return;
    }
    setState(() => _isLoadingMoreDestinations = true);
    try {
      final page = await client.fetchDestinations(
        offset: _destinationsNextOffset,
        limit: _destinationsPageLimit,
      );
      if (!mounted) return;
      final existingIds = _destinations.map((d) => d.destinationId).toSet();
      final fresh = page.items
          .where((item) => !existingIds.contains(item.destinationId))
          .toList();
      setState(() {
        _destinations = [..._destinations, ...fresh];
        _destinationsTotalCount = page.totalCount;
        _destinationsHasMore = page.hasMore;
        _destinationsNextOffset = page.offset + page.items.length;
        _destinationsPageLimit = page.limit;
        _isLoadingMoreDestinations = false;
      });
      widget.onDestinationsLoaded?.call(_destinations);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingMoreDestinations = false);
    }
  }

  Future<void> _openDestinationPlacesSheet() async {
    final client = _destinationsClient;
    if (client == null) return;
    final selectedDest = _destinations.firstWhere(
      (d) => d.destinationId == _selectedDestinationId,
      orElse: () => _destinations.first,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _DestinationPlacesSheet(
        destination: selectedDest,
        destinationsClient: client,
      ),
    );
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
    _loadDestinations();
    _refreshSavedCount();
  }

  @override
  void didUpdateWidget(covariant ItineraryPlannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incomingSnapshot = widget.externalSnapshot;
    if (incomingSnapshot != null &&
        incomingSnapshot != oldWidget.externalSnapshot) {
      setState(() {
        _itinerary = incomingSnapshot.itinerary;
        _reopenedSnapshot = incomingSnapshot;
        _selectedDestinationId = incomingSnapshot.itinerary.destinationId;
        _errorMessage = null;
      });
    }
    final incomingDestinationId = widget.externalDestinationId;
    if (incomingDestinationId != null &&
        incomingDestinationId != oldWidget.externalDestinationId &&
        incomingDestinationId != _selectedDestinationId &&
        _destinations.any((d) => d.destinationId == incomingDestinationId)) {
      setState(() {
        _selectedDestinationId = incomingDestinationId;
      });
    }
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
    widget.onSnapshotsChanged?.call();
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
    widget.onSnapshotsChanged?.call();
    if (!mounted || selected == null) return;
    setState(() {
      _itinerary = selected.itinerary;
      _reopenedSnapshot = selected;
      _errorMessage = null;
    });
    widget.onItineraryChanged?.call(selected.itinerary);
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
      widget.onItineraryChanged?.call(result);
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
      backgroundColor: widget.embeddedInShell ? Colors.transparent : null,
      appBar: AppBar(
        title: const Text('TravelApp'),
        actions: widget.showSavedActionInAppBar
            ? [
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
              ]
            : null,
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
              const Text(
                'Đang lập Itinerary từ dữ liệu Place và Review đã lập chỉ mục...',
              ),
              const SizedBox(height: 12),
              _buildLoadingSkeleton(context),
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
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Destination',
                border: OutlineInputBorder(),
              ),
              items: _destinations
                  .map(
                    (dest) => DropdownMenuItem(
                      value: dest.destinationId,
                      child: Text(
                        dest.displayLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedDestinationId = value);
                  widget.onDestinationChanged?.call(value);
                }
              },
            ),
            if (_destinationsClient != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openDestinationPlacesSheet,
                    icon: const Icon(Icons.place_outlined, size: 18),
                    label: const Text('Xem Place đã lập chỉ mục'),
                  ),
                  if (_destinationsHasMore)
                    OutlinedButton.icon(
                      onPressed: _isLoadingMoreDestinations
                          ? null
                          : _loadMoreDestinations,
                      icon: const Icon(Icons.expand_more, size: 18),
                      label: Text(
                        _isLoadingMoreDestinations
                            ? 'Đang tải...'
                            : 'Tải thêm Destination ($_destinationsTotalCount)',
                      ),
                    ),
                ],
              ),
            ],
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

  Widget _buildLoadingSkeleton(BuildContext context) {
    final placeholderColor =
        Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double widthFactor, double height) {
      return FractionallySizedBox(
        widthFactor: widthFactor,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: placeholderColor,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      );
    }

    return Column(
      key: const Key('itinerary-loading-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 2; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(0.45, 18),
                  const SizedBox(height: 10),
                  bar(0.85, 12),
                  const SizedBox(height: 8),
                  bar(0.70, 12),
                ],
              ),
            ),
          ),
      ],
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
                  '${item.timeSlot.wireValue} • ${item.placeType.wireValue} • '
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
              onTap: () => copySourceUrlWithFeedback(context, source.sourceUrl),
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

class _DestinationPlacesSheet extends StatefulWidget {
  const _DestinationPlacesSheet({
    required this.destination,
    required this.destinationsClient,
  });

  final DestinationSummary destination;
  final DestinationsApiClient destinationsClient;

  @override
  State<_DestinationPlacesSheet> createState() =>
      _DestinationPlacesSheetState();
}

class _DestinationPlacesSheetState extends State<_DestinationPlacesSheet> {
  final List<PlaceSummary> _places = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _nextOffset = 0;
  int _pageLimit = 20;
  int _totalCount = 0;
  String? _sourceQualityNote;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final page = await widget.destinationsClient.listDestinationPlaces(
        widget.destination.destinationId,
        offset: 0,
        limit: _pageLimit,
      );
      if (!mounted) return;
      setState(() {
        _places
          ..clear()
          ..addAll(page.items);
        _totalCount = page.totalCount;
        _hasMore = page.hasMore;
        _nextOffset = page.offset + page.items.length;
        _pageLimit = page.limit;
        _sourceQualityNote = page.sourceQualityNote;
        _isLoading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);
    try {
      final page = await widget.destinationsClient.listDestinationPlaces(
        widget.destination.destinationId,
        offset: _nextOffset,
        limit: _pageLimit,
      );
      if (!mounted) return;
      final existingIds = _places.map((p) => p.placeId).toSet();
      final fresh =
          page.items.where((p) => !existingIds.contains(p.placeId)).toList();
      setState(() {
        _places.addAll(fresh);
        _totalCount = page.totalCount;
        _hasMore = page.hasMore;
        _nextOffset = page.offset + page.items.length;
        _pageLimit = page.limit;
        _sourceQualityNote = page.sourceQualityNote ?? _sourceQualityNote;
        _isLoadingMore = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
        _isLoadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dest = widget.destination;
    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Place đã lập chỉ mục • ${dest.name}',
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            '${dest.province} • Hiển thị ${_places.length}/$_totalCount Place',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (_sourceQualityNote != null &&
                    _sourceQualityNote!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.tertiaryContainer
                          .withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _sourceQualityNote!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _errorMessage != null && _places.isEmpty
                          ? Center(child: Text(_errorMessage!))
                          : _places.isEmpty
                              ? const Center(
                                  child: Text('Chưa có Place nào được lập chỉ mục.'),
                                )
                              : ListView.builder(
                                  controller: scrollController,
                                  itemCount: _places.length + (_hasMore ? 1 : 0),
                                  itemBuilder: (context, index) {
                                    if (index == _places.length) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        child: OutlinedButton(
                                          onPressed:
                                              _isLoadingMore ? null : _loadMore,
                                          child: Text(
                                            _isLoadingMore
                                                ? 'Đang tải...'
                                                : 'Tải thêm',
                                          ),
                                        ),
                                      );
                                    }
                                    final place = _places[index];
                                    final isVerified = place.verificationStatus ==
                                        ReviewVerificationStatus.verified;
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        title: Text(place.name),
                                        subtitle: Text(
                                          '${place.placeType.wireValue} • Tier: ${place.budgetTier.wireValue}\n'
                                          'Khoảng giá: ${formatPriceRange(place.priceMin, place.priceMax, 'VND')} • ${place.avgDurationMins} phút\n'
                                          'Review: ${place.verifiedReviewCount} đã kiểm chứng / ${place.unverifiedReviewCount} chưa kiểm chứng • '
                                          '(${place.lat.toStringAsFixed(4)}, ${place.lng.toStringAsFixed(4)})',
                                        ),
                                        trailing: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              formatCurrency(
                                                place.estCost,
                                                'VND',
                                              ),
                                              style: theme.textTheme.labelMedium,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              isVerified
                                                  ? 'Đã kiểm chứng'
                                                  : 'Chưa kiểm chứng',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: isVerified
                                                    ? theme.colorScheme.primary
                                                    : theme.colorScheme
                                                        .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
