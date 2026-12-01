import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/widgets/itinerary_route_map.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/map_canvas_projection.dart';
import 'package:travelapp/widgets/place_summary_widgets.dart';

enum _MapViewMode { itinerary, places }

/// Dedicated `Bản đồ` tab supporting active `Itinerary` routes, pre-Itinerary
/// grounded DB `Place`s, PostGIS filter controls + quick generate CTA, and
/// focused-`Place` highlighting from `Khám phá`.
class MapTabScreen extends StatefulWidget {
  const MapTabScreen({
    super.key,
    this.isActive = true,
    required this.activeDestination,
    required this.activeItinerary,
    required this.apiClient,
    this.destinationsApiClient,
    this.focusedPlace,
    this.focusRequestVersion = 0,
    this.planningConfig = const PlanningConfig(),
    required this.onItineraryGenerated,
    required this.onGoHome,
  });

  final bool isActive;
  final DestinationSummary activeDestination;
  final Itinerary? activeItinerary;
  final ItineraryApiClient apiClient;
  final DestinationsApiClient? destinationsApiClient;
  final PlaceSummary? focusedPlace;
  final int focusRequestVersion;
  final PlanningConfig planningConfig;
  final ValueChanged<Itinerary> onItineraryGenerated;
  final VoidCallback onGoHome;

  @override
  State<MapTabScreen> createState() => _MapTabScreenState();
}

class _MapTabScreenState extends State<MapTabScreen> {
  double? _selectedRadiusKm;
  final Set<PlaceType> _selectedPlaceTypes = {};
  final Set<BudgetTier> _selectedBudgetTiers = {};

  List<PlaceSummary> _destinationPlaces = const [];
  String? _placesSourceQualityNote;
  bool _isLoadingPlaces = false;
  bool _isGenerating = false;
  String? _placesError;
  String? _generateError;
  String? _selectedPlaceId;
  String? _loadedForDestinationId;
  _MapViewMode _viewMode = _MapViewMode.itinerary;

  bool get _hasMatchingItinerary =>
      widget.activeItinerary != null &&
      widget.activeItinerary!.destinationId ==
          widget.activeDestination.destinationId;

  bool _itineraryContainsPlace(Itinerary itinerary, String placeId) {
    for (final day in itinerary.days) {
      for (final item in day.items) {
        if (item.placeId == placeId) return true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _syncFocusAndMode();
    if (widget.isActive) {
      _loadDestinationPlaces();
    }
  }

  @override
  void didUpdateWidget(covariant MapTabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final destinationChanged = widget.activeDestination.destinationId !=
        oldWidget.activeDestination.destinationId;
    final focusChanged =
        widget.focusRequestVersion != oldWidget.focusRequestVersion ||
            widget.focusedPlace?.placeId != oldWidget.focusedPlace?.placeId;
    final itineraryChanged = widget.activeItinerary != oldWidget.activeItinerary;
    final becameActive = widget.isActive && !oldWidget.isActive;

    if (destinationChanged) {
      _selectedPlaceId = null;
      _placesError = null;
      _generateError = null;
      _destinationPlaces = const [];
      _loadedForDestinationId = null;
    }
    if (focusChanged || itineraryChanged || destinationChanged) {
      _syncFocusAndMode();
    }
    if (widget.isActive &&
        (becameActive ||
            destinationChanged ||
            _loadedForDestinationId != widget.activeDestination.destinationId)) {
      _loadDestinationPlaces();
    }
  }

  void _syncFocusAndMode() {
    final focused = widget.focusedPlace;
    if (focused != null) {
      _selectedPlaceId = focused.placeId;
      final itinerary = widget.activeItinerary;
      if (itinerary != null &&
          itinerary.destinationId == widget.activeDestination.destinationId) {
        _viewMode = _itineraryContainsPlace(itinerary, focused.placeId)
            ? _MapViewMode.itinerary
            : _MapViewMode.places;
      } else {
        _viewMode = _MapViewMode.places;
      }
      return;
    }

    _viewMode =
        _hasMatchingItinerary ? _MapViewMode.itinerary : _MapViewMode.places;
  }

  Future<void> _loadDestinationPlaces() async {
    final client = widget.destinationsApiClient;
    if (client == null) {
      if (mounted) {
        setState(() {
          _destinationPlaces = const [];
          _placesError = null;
          _isLoadingPlaces = false;
        });
      }
      return;
    }

    final targetDestinationId = widget.activeDestination.destinationId;
    setState(() {
      _isLoadingPlaces = true;
      _placesError = null;
    });

    try {
      final page = await client.listDestinationPlaces(
        targetDestinationId,
        offset: 0,
        limit: 50,
        placeType:
            _selectedPlaceTypes.length == 1 ? _selectedPlaceTypes.first : null,
        budgetTier: _selectedBudgetTiers.length == 1
            ? _selectedBudgetTiers.first
            : null,
      );
      if (!mounted ||
          widget.activeDestination.destinationId != targetDestinationId) {
        return;
      }
      setState(() {
        _destinationPlaces = page.items;
        _placesSourceQualityNote = page.sourceQualityNote;
        _loadedForDestinationId = targetDestinationId;
        _placesError = null;
        _isLoadingPlaces = false;
      });
    } catch (err) {
      if (!mounted ||
          widget.activeDestination.destinationId != targetDestinationId) {
        return;
      }
      setState(() {
        _destinationPlaces = const [];
        _placesError = err.toString();
        _loadedForDestinationId = targetDestinationId;
        _isLoadingPlaces = false;
      });
    }
  }

  List<PlaceSummary> get _visiblePlaces {
    final merged = <PlaceSummary>[..._destinationPlaces];
    final focused = widget.focusedPlace;
    if (focused != null &&
        !merged.any((place) => place.placeId == focused.placeId)) {
      merged.add(focused);
    }

    return merged.where((place) {
      if (focused != null && place.placeId == focused.placeId) {
        return true;
      }
      if (_selectedPlaceTypes.isNotEmpty &&
          !_selectedPlaceTypes.contains(place.placeType)) {
        return false;
      }
      if (_selectedBudgetTiers.isNotEmpty &&
          !_selectedBudgetTiers.contains(place.budgetTier)) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _quickGenerateItinerary() async {
    setState(() {
      _isGenerating = true;
      _generateError = null;
    });

    try {
      final generated = await widget.apiClient.generateItinerary(
        GenerateItineraryRequest(
          destinationId: widget.activeDestination.destinationId,
          days: widget.planningConfig.days,
          budgetMode: widget.planningConfig.budgetMode,
          preferences: widget.planningConfig.preferences,
          radiusKm: _selectedRadiusKm,
          placeTypes: _selectedPlaceTypes.toList(),
          budgetTiers: _selectedBudgetTiers.toList(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _isGenerating = false;
        _viewMode = _MapViewMode.itinerary;
      });
      widget.onItineraryGenerated(generated);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _isGenerating = false;
        _generateError = err.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasItinerary = _hasMatchingItinerary;
    final showRouteMap = hasItinerary && _viewMode == _MapViewMode.itinerary;
    final visiblePlaces = _visiblePlaces;
    final titleDestination = hasItinerary
        ? widget.activeItinerary!.destinationName
        : widget.activeDestination.name;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text('Bản đồ • $titleDestination')),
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
            if (_generateError != null) ...[
              TintedGlassBanner(
                backgroundColor:
                    theme.colorScheme.errorContainer.withValues(alpha: 0.72),
                child: Text(
                  _generateError!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (hasItinerary) ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    key: const Key('map-mode-itinerary'),
                    label: const Text('Lộ trình'),
                    selected: _viewMode == _MapViewMode.itinerary,
                    onSelected: (_) {
                      setState(() => _viewMode = _MapViewMode.itinerary);
                    },
                  ),
                  ChoiceChip(
                    key: const Key('map-mode-places'),
                    label: const Text('Place DB'),
                    selected: _viewMode == _MapViewMode.places,
                    onSelected: (_) {
                      setState(() => _viewMode = _MapViewMode.places);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (showRouteMap)
              ItineraryRouteMap(
                itinerary: widget.activeItinerary!,
                focusedPlaceId: widget.focusedPlace?.placeId,
              )
            else if (_isLoadingPlaces && visiblePlaces.isEmpty)
              GlassSurface(
                child: const LottieStateView(
                  state: LottieVisualState.loading,
                  size: 72,
                  title: 'Đang tải toạ độ Place...',
                  subtitle:
                      'Đang lấy danh sách Place đã lập chỉ mục từ cơ sở dữ liệu.',
                ),
              )
            else if (_placesError != null && visiblePlaces.isEmpty)
              GlassSurface(
                child: LottieStateView(
                  state: LottieVisualState.empty,
                  title: 'Cần kết nối mạng để tải toạ độ Place',
                  subtitle: _placesError!,
                  action: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _loadDestinationPlaces,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử lại'),
                      ),
                      OutlinedButton.icon(
                        onPressed: widget.onGoHome,
                        icon: const Icon(Icons.home_outlined),
                        label: const Text('Về Trang chủ'),
                      ),
                    ],
                  ),
                ),
              )
            else if (visiblePlaces.isEmpty)
              GlassSurface(
                child: LottieStateView(
                  state: LottieVisualState.empty,
                  title: 'Chưa có Place khớp bộ lọc trên Bản đồ',
                  subtitle:
                      'Thử nới lỏng bộ lọc hoặc về Trang chủ để lập Itinerary từ dữ liệu DB.',
                  action: OutlinedButton.icon(
                    onPressed: widget.onGoHome,
                    icon: const Icon(Icons.home_outlined),
                    label: const Text('Về Trang chủ'),
                  ),
                ),
              )
            else
              _buildDestinationPlacesMap(context, visiblePlaces),
            const SizedBox(height: 12),
            _buildFilterCard(context, hasItinerary, showRouteMap),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterCard(
    BuildContext context,
    bool hasItinerary,
    bool showRouteMap,
  ) {
    final theme = Theme.of(context);
    return GlassSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            showRouteMap
                ? 'Bộ lọc Place DB & Tạo lại lộ trình:'
                : 'Bộ lọc Place DB:',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Bán kính PostGIS (áp dụng khi tạo Itinerary):',
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: kPostgisRadiusOptions.map((option) {
              return ChoiceChip(
                key: Key('map-filter-radius-${option.keySuffix}'),
                label: Text(option.label),
                selected: _selectedRadiusKm == option.radiusKm,
                onSelected: (_) {
                  setState(() => _selectedRadiusKm = option.radiusKm);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          PlaceFilterChipGroups(
            keyPrefix: 'map-filter',
            selectedTypes: _selectedPlaceTypes,
            selectedTiers: _selectedBudgetTiers,
            onToggleType: (type, isSelected) {
              setState(() {
                if (isSelected) {
                  _selectedPlaceTypes.add(type);
                } else {
                  _selectedPlaceTypes.remove(type);
                }
              });
              _loadDestinationPlaces();
            },
            onToggleTier: (tier, isSelected) {
              setState(() {
                if (isSelected) {
                  _selectedBudgetTiers.add(tier);
                } else {
                  _selectedBudgetTiers.remove(tier);
                }
              });
              _loadDestinationPlaces();
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('map-quick-generate-cta'),
              onPressed: _isGenerating ? null : _quickGenerateItinerary,
              icon: _isGenerating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_outlined),
              label: Text(
                hasItinerary
                    ? 'Tạo lại Itinerary theo bộ lọc'
                    : 'Tạo Itinerary nhanh',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDestinationPlacesMap(
    BuildContext context,
    List<PlaceSummary> places,
  ) {
    final theme = Theme.of(context);
    PlaceSummary? selectedPlace;
    if (_selectedPlaceId != null) {
      // Prefer DB-backed PlaceSummary from _destinationPlaces over focusedPlace.
      for (final place in _destinationPlaces) {
        if (place.placeId == _selectedPlaceId) {
          selectedPlace = place;
          break;
        }
      }
      if (selectedPlace == null) {
        for (final place in places) {
          if (place.placeId == _selectedPlaceId) {
            selectedPlace = place;
            break;
          }
        }
      }
    }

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
                'Place đã lập chỉ mục (${places.length})',
                style: theme.textTheme.titleMedium,
              ),
              Text(
                'Toạ độ DB (không bịa ngoài DB)',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (_placesSourceQualityNote != null &&
              _placesSourceQualityNote!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _placesSourceQualityNote!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 10),
          MapCanvasBox(
            canvasKey: const Key('destination-places-map-canvas'),
            painterBuilder: (_, gridColor) =>
                _DestinationGridPainter(gridColor: gridColor),
            markersBuilder: (canvasSize) {
              final offsets = projectGeoCoordinates(
                places.map((p) => (p.lat, p.lng)).toList(),
                canvasSize,
              );
              return [
                for (var i = 0; i < places.length; i++)
                  _buildPlacePin(
                    context,
                    places[i],
                    offsets[i],
                    isSelected: selectedPlace?.placeId == places[i].placeId,
                    isFocused:
                        widget.focusedPlace?.placeId == places[i].placeId,
                  ),
              ];
            },
          ),
          const SizedBox(height: 10),
          if (selectedPlace == null)
            Text(
              'Chạm vào điểm đánh dấu trên bản đồ để xem chi tiết Place.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Container(
              key: const Key('destination-place-inspector'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: PlaceSummaryHeaderAndMeta(place: selectedPlace),
            ),
        ],
      ),
    );
  }

  Widget _buildPlacePin(
    BuildContext context,
    PlaceSummary place,
    Offset offset, {
    required bool isSelected,
    required bool isFocused,
  }) {
    final theme = Theme.of(context);
    final highlighted = isSelected || isFocused;
    return Positioned(
      left: offset.dx - 15,
      top: offset.dy - 15,
      child: GestureDetector(
        key: Key('destination-place-marker-${place.placeId}'),
        onTap: () {
          setState(() {
            _selectedPlaceId = place.placeId;
          });
        },
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: highlighted
                ? theme.colorScheme.secondary
                : theme.colorScheme.primary,
            shape: BoxShape.circle,
            border: Border.all(
              color: highlighted ? Colors.amberAccent : Colors.white,
              width: highlighted ? 3 : 2,
            ),
            boxShadow: [
              BoxShadow(
                color: highlighted
                    ? theme.colorScheme.secondary.withValues(alpha: 0.5)
                    : Colors.black26,
                blurRadius: highlighted ? 8 : 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Icon(
            switch (place.placeType) {
              PlaceType.eating => Icons.restaurant,
              PlaceType.cafe => Icons.local_cafe,
              PlaceType.lodging => Icons.hotel,
              PlaceType.sightseeing => Icons.place,
            },
            size: 16,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _DestinationGridPainter extends CustomPainter {
  const _DestinationGridPainter({required this.gridColor});

  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    paintMapGrid(canvas, size, gridColor);
  }

  @override
  bool shouldRepaint(covariant _DestinationGridPainter oldDelegate) {
    return oldDelegate.gridColor != gridColor;
  }
}
