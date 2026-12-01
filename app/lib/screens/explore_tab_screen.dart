import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/place_summary_widgets.dart';
import 'package:travelapp/widgets/staggered_entrance.dart';

/// Dedicated `Khám phá` tab for paginated Vietnam-wide `Destination` and `Place`
/// discovery with `PlaceType`/`BudgetTier` filtering, honest verification
/// indicators, and direct cross-tab jumps to `Bản đồ` and `Video`.
class ExploreTabScreen extends StatefulWidget {
  const ExploreTabScreen({
    super.key,
    this.isActive = false,
    required this.activeDestinationId,
    required this.fallbackDestinations,
    this.destinationsApiClient,
    this.onDestinationsLoaded,
    required this.onSelectDestination,
    required this.onFocusPlaceOnMap,
    required this.onOpenPlaceVideo,
  });

  final bool isActive;
  final String activeDestinationId;
  final List<DestinationSummary> fallbackDestinations;
  final DestinationsApiClient? destinationsApiClient;
  final ValueChanged<List<DestinationSummary>>? onDestinationsLoaded;
  final ValueChanged<String> onSelectDestination;
  final void Function(String destinationId, PlaceSummary place)
      onFocusPlaceOnMap;
  final ValueChanged<PlaceTarget> onOpenPlaceVideo;

  @override
  State<ExploreTabScreen> createState() => _ExploreTabScreenState();
}

class _ExploreTabScreenState extends State<ExploreTabScreen> {
  List<DestinationSummary> _destinations = const [];
  bool _destinationsLoadedFromServer = false;
  bool _isLoadingMoreDestinations = false;
  bool _destinationsHasMore = false;
  int _destinationsNextOffset = 0;
  int _destinationsPageLimit = 20;
  int _destinationsTotalCount = 0;
  bool _destinationsOfflineFallback = false;

  final List<PlaceSummary> _places = [];
  bool _isLoadingPlaces = false;
  bool _isLoadingMorePlaces = false;
  bool _placesHasMore = false;
  int _placesNextOffset = 0;
  int _placesPageLimit = 20;
  int _placesTotalCount = 0;
  String? _sourceQualityNote;
  String? _placesError;
  String? _loadedPlacesDestinationId;

  PlaceType? _selectedPlaceType;
  BudgetTier? _selectedBudgetTier;

  @override
  void initState() {
    super.initState();
    _destinations = widget.fallbackDestinations;
    if (widget.isActive) {
      _activateAndLoad();
    }
  }

  @override
  void didUpdateWidget(covariant ExploreTabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final becameActive = widget.isActive && !oldWidget.isActive;
    final destinationChanged =
        widget.activeDestinationId != oldWidget.activeDestinationId;

    if (!_destinationsLoadedFromServer &&
        widget.fallbackDestinations != oldWidget.fallbackDestinations) {
      _destinations = widget.fallbackDestinations;
    }

    if (becameActive) {
      _activateAndLoad();
      return;
    }

    if (widget.isActive &&
        destinationChanged &&
        _loadedPlacesDestinationId != widget.activeDestinationId) {
      _loadInitialPlaces();
    }
  }

  void _activateAndLoad() {
    if (!_destinationsLoadedFromServer) {
      _loadInitialDestinations();
    }
    if (_loadedPlacesDestinationId != widget.activeDestinationId) {
      _loadInitialPlaces();
    }
  }

  DestinationSummary get _activeDestination {
    for (final dest in _destinations) {
      if (dest.destinationId == widget.activeDestinationId) {
        return dest;
      }
    }
    if (_destinations.isNotEmpty) return _destinations.first;
    return const DestinationSummary(
      destinationId: 'da-lat',
      name: 'Đà Lạt',
      province: 'Lâm Đồng',
      placeCount: 0,
      verifiedReviewCount: 0,
      unverifiedReviewCount: 0,
    );
  }

  Future<void> _loadInitialDestinations() async {
    final client = widget.destinationsApiClient;
    if (client == null) {
      setState(() {
        _destinations = widget.fallbackDestinations;
        _destinationsOfflineFallback = true;
      });
      return;
    }

    try {
      final page = await client.fetchDestinations(offset: 0, limit: 20);
      if (!mounted) return;
      if (page.items.isEmpty) {
        setState(() {
          _destinations = widget.fallbackDestinations;
          _destinationsHasMore = false;
          _destinationsOfflineFallback = true;
        });
        return;
      }
      setState(() {
        _destinations = page.items;
        _destinationsTotalCount = page.totalCount;
        _destinationsHasMore = page.hasMore;
        _destinationsNextOffset = page.offset + page.items.length;
        _destinationsPageLimit = page.limit;
        _destinationsLoadedFromServer = true;
        _destinationsOfflineFallback = false;
      });
      widget.onDestinationsLoaded?.call(_destinations);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _destinations = widget.fallbackDestinations;
        _destinationsOfflineFallback = true;
      });
    }
  }

  Future<void> _loadMoreDestinations() async {
    final client = widget.destinationsApiClient;
    if (client == null ||
        _isLoadingMoreDestinations ||
        !_destinationsHasMore) {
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

  Future<void> _loadInitialPlaces() async {
    final targetDestinationId = widget.activeDestinationId;
    final client = widget.destinationsApiClient;
    if (client == null) {
      setState(() {
        _places.clear();
        _isLoadingPlaces = false;
        _placesHasMore = false;
        _loadedPlacesDestinationId = targetDestinationId;
        _placesError = null;
      });
      return;
    }

    setState(() {
      _isLoadingPlaces = true;
      _placesError = null;
    });

    try {
      final page = await client.listDestinationPlaces(
        targetDestinationId,
        offset: 0,
        limit: _placesPageLimit,
        placeType: _selectedPlaceType,
        budgetTier: _selectedBudgetTier,
      );
      if (!mounted || widget.activeDestinationId != targetDestinationId) {
        return;
      }
      setState(() {
        _places
          ..clear()
          ..addAll(page.items);
        _placesTotalCount = page.totalCount;
        _placesHasMore = page.hasMore;
        _placesNextOffset = page.offset + page.items.length;
        _placesPageLimit = page.limit;
        _sourceQualityNote = page.sourceQualityNote;
        _loadedPlacesDestinationId = targetDestinationId;
        _isLoadingPlaces = false;
      });
    } catch (err) {
      if (!mounted || widget.activeDestinationId != targetDestinationId) {
        return;
      }
      setState(() {
        _places.clear();
        _placesHasMore = false;
        _placesError = err.toString();
        _loadedPlacesDestinationId = targetDestinationId;
        _isLoadingPlaces = false;
      });
    }
  }

  Future<void> _loadMorePlaces() async {
    final client = widget.destinationsApiClient;
    if (client == null || _isLoadingMorePlaces || !_placesHasMore) {
      return;
    }
    final targetDestinationId = widget.activeDestinationId;
    setState(() => _isLoadingMorePlaces = true);

    try {
      final page = await client.listDestinationPlaces(
        targetDestinationId,
        offset: _placesNextOffset,
        limit: _placesPageLimit,
        placeType: _selectedPlaceType,
        budgetTier: _selectedBudgetTier,
      );
      if (!mounted || widget.activeDestinationId != targetDestinationId) {
        return;
      }
      final existingIds = _places.map((p) => p.placeId).toSet();
      final fresh =
          page.items.where((p) => !existingIds.contains(p.placeId)).toList();
      setState(() {
        _places.addAll(fresh);
        _placesTotalCount = page.totalCount;
        _placesHasMore = page.hasMore;
        _placesNextOffset = page.offset + page.items.length;
        _placesPageLimit = page.limit;
        _sourceQualityNote = page.sourceQualityNote ?? _sourceQualityNote;
        _isLoadingMorePlaces = false;
      });
    } catch (err) {
      if (!mounted || widget.activeDestinationId != targetDestinationId) {
        return;
      }
      setState(() {
        _placesError = err.toString();
        _isLoadingMorePlaces = false;
      });
    }
  }

  void _selectDestination(String destinationId) {
    if (destinationId == widget.activeDestinationId) return;
    widget.onSelectDestination(destinationId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeDest = _activeDestination;
    final destCountLabel = _destinationsTotalCount > 0
        ? '${_destinations.length}/$_destinationsTotalCount'
        : '${_destinations.length}';

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Khám phá Destination')),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Destination Việt Nam ($destCountLabel)',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (_destinationsOfflineFallback)
                  TextButton(
                    onPressed: _loadInitialDestinations,
                    child: const Text('Khả dụng offline • Thử lại'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _destinations.length; i++) ...[
              _buildDestinationCard(context, _destinations[i], i),
              const SizedBox(height: 8),
            ],
            if (_destinationsHasMore)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: OutlinedButton.icon(
                  key: const Key('explore-load-more-destinations'),
                  onPressed:
                      _isLoadingMoreDestinations ? null : _loadMoreDestinations,
                  icon: const Icon(Icons.expand_more, size: 18),
                  label: Text(
                    _isLoadingMoreDestinations
                        ? 'Đang tải Destination...'
                        : 'Tải thêm Destination ($_destinationsTotalCount)',
                  ),
                ),
              ),
            const SizedBox(height: 8),
            _buildPlacesFilterCard(context, activeDest),
            if (_sourceQualityNote != null &&
                _sourceQualityNote!.isNotEmpty) ...[
              const SizedBox(height: 10),
              TintedGlassBanner(
                backgroundColor:
                    theme.colorScheme.tertiaryContainer.withValues(alpha: 0.65),
                child: Text(
                  _sourceQualityNote!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_isLoadingPlaces && _places.isEmpty)
              GlassSurface(
                child: const LottieStateView(
                  state: LottieVisualState.loading,
                  size: 72,
                  title: 'Đang tải Place đã lập chỉ mục...',
                  subtitle: 'Đang truy vấn dữ liệu Destination từ máy chủ.',
                ),
              )
            else if (widget.destinationsApiClient == null ||
                (_placesError != null && _places.isEmpty))
              GlassSurface(
                child: LottieStateView(
                  state: LottieVisualState.empty,
                  title: 'Cần kết nối mạng để tải danh sách Place',
                  subtitle: _placesError ??
                      'Kết nối mạng để duyệt Place theo PlaceType, BudgetTier và xem Review.',
                  action: widget.destinationsApiClient != null
                      ? FilledButton.icon(
                          onPressed: _loadInitialPlaces,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Thử lại'),
                        )
                      : null,
                ),
              )
            else if (_places.isEmpty)
              GlassSurface(
                child: const LottieStateView(
                  state: LottieVisualState.empty,
                  title: 'Không có Place khớp bộ lọc',
                  subtitle:
                      'Thử xoá bớt bộ lọc PlaceType hoặc BudgetTier để xem thêm Place.',
                ),
              )
            else ...[
              for (var i = 0; i < _places.length; i++) ...[
                _buildPlaceCard(context, _places[i], i),
                const SizedBox(height: 10),
              ],
              if (_placesHasMore)
                OutlinedButton.icon(
                  key: const Key('explore-load-more-places'),
                  onPressed: _isLoadingMorePlaces ? null : _loadMorePlaces,
                  icon: const Icon(Icons.expand_more, size: 18),
                  label: Text(
                    _isLoadingMorePlaces
                        ? 'Đang tải Place...'
                        : 'Tải thêm Place (${_places.length}/$_placesTotalCount)',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDestinationCard(
    BuildContext context,
    DestinationSummary dest,
    int index,
  ) {
    final theme = Theme.of(context);
    final isSelected = dest.destinationId == widget.activeDestinationId;

    return StaggeredEntrance(
      index: index,
      child: GlassSurface(
        padding: const EdgeInsets.all(12),
        child: InkWell(
          key: Key('explore-destination-${dest.destinationId}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _selectDestination(dest.destinationId),
          child: Row(
            children: [
              Icon(
                isSelected ? Icons.check_circle_rounded : Icons.place_outlined,
                color: isSelected
                    ? theme.colorScheme.secondary
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dest.name, style: theme.textTheme.titleSmall),
                    Text(
                      '${dest.province} • ${dest.placeCount} Place • '
                      '${dest.verifiedReviewCount}/${dest.verifiedReviewCount + dest.unverifiedReviewCount} kiểm chứng',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: isSelected
                    ? theme.colorScheme.secondary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlacesFilterCard(
    BuildContext context,
    DestinationSummary activeDest,
  ) {
    final theme = Theme.of(context);
    return GlassSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Place tại ${activeDest.name}',
                style: theme.textTheme.titleMedium,
              ),
              if (_placesTotalCount > 0)
                Text(
                  'Hiển thị ${_places.length}/$_placesTotalCount Place',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          PlaceFilterChipGroups(
            keyPrefix: 'explore-filter',
            selectedTypes:
                _selectedPlaceType == null ? const {} : {_selectedPlaceType!},
            selectedTiers:
                _selectedBudgetTier == null ? const {} : {_selectedBudgetTier!},
            typeHeading: 'Lọc theo PlaceType:',
            tierHeading: 'Lọc theo BudgetTier:',
            onToggleType: (type, isSelected) {
              setState(() {
                _selectedPlaceType = isSelected ? type : null;
              });
              _loadInitialPlaces();
            },
            onToggleTier: (tier, isSelected) {
              setState(() {
                _selectedBudgetTier = isSelected ? tier : null;
              });
              _loadInitialPlaces();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceCard(
    BuildContext context,
    PlaceSummary place,
    int index,
  ) {
    return StaggeredEntrance(
      index: index,
      child: GlassSurface(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PlaceSummaryHeaderAndMeta(place: place),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  key: Key('explore-place-map-${place.placeId}'),
                  onPressed: () => widget.onFocusPlaceOnMap(
                    widget.activeDestinationId,
                    place,
                  ),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Bản đồ'),
                ),
                FilledButton.tonalIcon(
                  key: Key('explore-place-video-${place.placeId}'),
                  onPressed: () => widget.onOpenPlaceVideo(
                    PlaceTarget(
                      placeId: place.placeId,
                      placeName: place.name,
                      place: place,
                    ),
                  ),
                  icon: const Icon(Icons.play_circle_outline, size: 18),
                  label: const Text('Video'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
