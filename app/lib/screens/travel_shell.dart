import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/screens/explore_tab_screen.dart';
import 'package:travelapp/screens/itinerary_planner_screen.dart';
import 'package:travelapp/screens/map_tab_screen.dart';
import 'package:travelapp/screens/saved_itineraries_screen.dart';
import 'package:travelapp/services/external_url_launcher.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';
import 'package:travelapp/theme/app_theme.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/liquid_glass_bottom_bar.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/review_video_feed.dart';

/// 5-tab stateful Liquid Glass shell preserving tab state across switches.
class TravelShell extends StatefulWidget {
  const TravelShell({
    super.key,
    required this.apiClient,
    this.reviewsApiClient,
    this.destinationsApiClient,
    this.videoControllerFactory,
    this.snapshotStore,
    this.favoritePlacesStore,
    this.externalUrlLauncher,
  });

  final ItineraryApiClient apiClient;
  final PlaceReviewsApiClient? reviewsApiClient;
  final DestinationsApiClient? destinationsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final ItinerarySnapshotStore? snapshotStore;
  final FavoritePlacesStore? favoritePlacesStore;
  final ExternalUrlLauncher? externalUrlLauncher;

  @override
  State<TravelShell> createState() => _TravelShellState();
}

class _TravelShellState extends State<TravelShell> {
  /// The Video tab is always dark (feed, app bar and menu bar) regardless of
  /// platform brightness, like a full-screen video player.
  static final ThemeData _videoTheme = AppTheme.nightObsidian();

  TravelTab _selectedTab = TravelTab.home;
  Itinerary? _activeItinerary;
  SavedItinerarySnapshot? _externalSnapshot;
  String _activeDestinationId = 'da-lat';
  List<DestinationSummary> _destinations =
      ItineraryPlannerScreen.defaultDestinations;
  PlanningConfig _planningConfig = const PlanningConfig();
  PlaceSummary? _focusedMapPlace;
  int _mapFocusVersion = 0;
  PlaceTarget? _videoTargetPlace;
  int _savedCount = 0;
  int _savedRefreshVersion = 0;
  Set<String> _favoritePlaceIds = const {};
  ItinerarySnapshotStore? _fallbackSnapshotStore;
  FavoritePlacesStore? _fallbackFavoritePlacesStore;

  ItinerarySnapshotStore get _snapshotStore =>
      widget.snapshotStore ??
      (_fallbackSnapshotStore ??= SharedPreferencesItinerarySnapshotStore());

  FavoritePlacesStore get _favoritePlacesStore =>
      widget.favoritePlacesStore ??
      (_fallbackFavoritePlacesStore ??= SharedPreferencesFavoritePlacesStore());

  PlaceReviewsApiClient? get _reviewsClient =>
      widget.reviewsApiClient ??
      (widget.apiClient is PlaceReviewsApiClient
          ? widget.apiClient as PlaceReviewsApiClient
          : null);

  DestinationsApiClient? get _destinationsClient =>
      widget.destinationsApiClient ??
      (widget.apiClient is DestinationsApiClient
          ? widget.apiClient as DestinationsApiClient
          : null);

  DestinationSummary get _activeDestination {
    for (final dest in _destinations) {
      if (dest.destinationId == _activeDestinationId) {
        return dest;
      }
    }
    return _destinations.first;
  }

  @override
  void initState() {
    super.initState();
    _refreshSavedCounts();
  }

  Future<T> _loadOrFallback<T>(Future<T> Function() loader, T fallback) async {
    try {
      return await loader();
    } on MissingPluginException {
      return fallback;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> _refreshSavedCounts() async {
    final snapshots = await _loadOrFallback(
      _snapshotStore.listSnapshots,
      const <SavedItinerarySnapshot>[],
    );
    final favorites = await _loadOrFallback(
      _favoritePlacesStore.listFavorites,
      const <FavoritePlace>[],
    );

    if (!mounted) return;
    setState(() {
      _favoritePlaceIds = Set.unmodifiable(
        favorites.map((item) => item.placeId),
      );
      _savedCount = snapshots.length + _favoritePlaceIds.length;
    });
  }

  void _selectTab(TravelTab tab) {
    if (_selectedTab == tab) return;
    setState(() {
      _selectedTab = tab;
      if (tab == TravelTab.saved) {
        _savedRefreshVersion += 1;
      }
    });
  }

  void _handleOpenSavedSnapshot(SavedItinerarySnapshot snapshot) {
    setState(() {
      _externalSnapshot = snapshot;
      _activeItinerary = snapshot.itinerary;
      _activeDestinationId = snapshot.itinerary.destinationId;
      _focusedMapPlace = null;
      _videoTargetPlace = null;
      _selectedTab = TravelTab.home;
    });
  }

  void _handleOpenPlaceVideo(PlaceTarget target) {
    setState(() {
      _videoTargetPlace = target;
      _selectedTab = TravelTab.video;
    });
  }

  void _handleFocusPlaceOnMap(String destinationId, PlaceSummary place) {
    setState(() {
      _activeDestinationId = destinationId;
      _focusedMapPlace = place;
      _mapFocusVersion += 1;
      _selectedTab = TravelTab.map;
    });
  }

  Future<bool> _handleSaveFavoritePlace(FavoritePlace place) async {
    await _favoritePlacesStore.saveFavorite(place);
    if (!mounted) return true;
    setState(() {
      _favoritePlaceIds = Set.unmodifiable({
        ..._favoritePlaceIds,
        place.placeId,
      });
      _savedRefreshVersion += 1;
    });
    await _refreshSavedCounts();
    return true;
  }

  Future<bool> _handleToggleFavoritePlace(FavoritePlace place) async {
    final saved = await _favoritePlacesStore.toggleFavorite(place);
    if (!mounted) return saved;
    final nextIds = _favoritePlaceIds.toSet();
    if (saved) {
      nextIds.add(place.placeId);
    } else {
      nextIds.remove(place.placeId);
    }
    setState(() {
      _favoritePlaceIds = Set.unmodifiable(nextIds);
      _savedRefreshVersion += 1;
    });
    await _refreshSavedCounts();
    return saved;
  }

  void _mergeDestinations(List<DestinationSummary> incoming) {
    if (incoming.isEmpty) return;
    final byId = <String, DestinationSummary>{
      for (final d in _destinations) d.destinationId: d,
    };
    for (final d in incoming) {
      byId[d.destinationId] = d;
    }
    final ordered = <DestinationSummary>[];
    final seen = <String>{};
    for (final d in incoming) {
      if (seen.add(d.destinationId)) {
        ordered.add(byId[d.destinationId]!);
      }
    }
    for (final d in _destinations) {
      if (seen.add(d.destinationId)) {
        ordered.add(d);
      }
    }
    _destinations = ordered;
  }

  @override
  Widget build(BuildContext context) {
    return AuroraBackdrop(
      child: Scaffold(
        extendBody: true,
        backgroundColor: Colors.transparent,
        body: IndexedStack(
          index: _selectedTab.index,
          children: [
            TickerMode(
              enabled: _selectedTab == TravelTab.home,
              child: ItineraryPlannerScreen(
                apiClient: widget.apiClient,
                destinationsApiClient: widget.destinationsApiClient,
                snapshotStore: _snapshotStore,
                favoritePlacesStore: _favoritePlacesStore,
                favoritePlaceIds: _favoritePlaceIds,
                onFocusPlaceOnMap: (place) => _handleFocusPlaceOnMap(
                  _activeDestination.destinationId,
                  place,
                ),
                onOpenPlaceVideo: _handleOpenPlaceVideo,
                showSavedActionInAppBar: false,
                embeddedInShell: true,
                externalSnapshot: _externalSnapshot,
                externalItinerary: _activeItinerary,
                externalDestinationId: _activeDestinationId,
                externalDestinations: _destinations,
                onItineraryChanged: (itinerary) {
                  setState(() {
                    _activeItinerary = itinerary;
                    _videoTargetPlace = null;
                    if (itinerary != null) {
                      _activeDestinationId = itinerary.destinationId;
                    }
                  });
                },
                onDestinationChanged: (destinationId) {
                  setState(() {
                    _activeDestinationId = destinationId;
                    _focusedMapPlace = null;
                    _videoTargetPlace = null;
                  });
                },
                onDestinationsLoaded: (destinations) {
                  setState(() => _mergeDestinations(destinations));
                },
                onPlanningConfigChanged: (config) {
                  setState(() => _planningConfig = config);
                },
                onSnapshotsChanged: () {
                  _refreshSavedCounts();
                  setState(() => _savedRefreshVersion += 1);
                },
                onFavoritesChanged: () {
                  _refreshSavedCounts();
                  setState(() => _savedRefreshVersion += 1);
                },
              ),
            ),
            TickerMode(
              enabled: _selectedTab == TravelTab.map,
              child: MapTabScreen(
                isActive: _selectedTab == TravelTab.map,
                activeDestination: _activeDestination,
                activeItinerary: _activeItinerary,
                apiClient: widget.apiClient,
                destinationsApiClient: _destinationsClient,
                focusedPlace: _focusedMapPlace,
                focusRequestVersion: _mapFocusVersion,
                planningConfig: _planningConfig,
                onItineraryGenerated: (itinerary) {
                  setState(() {
                    _activeItinerary = itinerary;
                    _activeDestinationId = itinerary.destinationId;
                    _videoTargetPlace = null;
                  });
                },
                onGoHome: () => _selectTab(TravelTab.home),
              ),
            ),
            Theme(
              data: _videoTheme,
              child: TickerMode(
                enabled: _selectedTab == TravelTab.video,
                child: _ShellVideoTab(
                  isActive: _selectedTab == TravelTab.video,
                  activeDestination: _activeDestination,
                  targetPlace: _videoTargetPlace,
                  reviewsApiClient: _reviewsClient,
                  videoControllerFactory: widget.videoControllerFactory,
                  externalUrlLauncher: widget.externalUrlLauncher,
                  favoritePlaceIds: _favoritePlaceIds,
                  onSaveFavoritePlace: _handleSaveFavoritePlace,
                  onToggleFavoritePlace: _handleToggleFavoritePlace,
                  onFocusPlaceOnMap: (place) => _handleFocusPlaceOnMap(
                    _activeDestination.destinationId,
                    place,
                  ),
                  onClearTargetPlace: () {
                    setState(() => _videoTargetPlace = null);
                  },
                  onGoHome: () => _selectTab(TravelTab.home),
                ),
              ),
            ),
            TickerMode(
              enabled: _selectedTab == TravelTab.explore,
              child: ExploreTabScreen(
                isActive: _selectedTab == TravelTab.explore,
                activeDestinationId: _activeDestinationId,
                fallbackDestinations: _destinations,
                destinationsApiClient: _destinationsClient,
                onDestinationsLoaded: (destinations) {
                  setState(() => _mergeDestinations(destinations));
                },
                onSelectDestination: (destinationId) {
                  setState(() {
                    _activeDestinationId = destinationId;
                    _focusedMapPlace = null;
                    _videoTargetPlace = null;
                  });
                },
                onFocusPlaceOnMap: _handleFocusPlaceOnMap,
                onOpenPlaceVideo: _handleOpenPlaceVideo,
              ),
            ),
            TickerMode(
              enabled: _selectedTab == TravelTab.saved,
              child: SavedItinerariesScreen(
                snapshotStore: _snapshotStore,
                favoritePlacesStore: _favoritePlacesStore,
                embeddedInShell: true,
                refreshVersion: _savedRefreshVersion,
                onSnapshotsChanged: _refreshSavedCounts,
                onFavoritesChanged: _refreshSavedCounts,
                onSelectSnapshot: _handleOpenSavedSnapshot,
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Theme(
              data: _selectedTab == TravelTab.video
                  ? _videoTheme
                  : Theme.of(context),
              child: LiquidGlassBottomBar(
                selectedTab: _selectedTab,
                onSelectTab: _selectTab,
                savedCount: _savedCount,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShellVideoTab extends StatelessWidget {
  const _ShellVideoTab({
    required this.isActive,
    required this.activeDestination,
    required this.targetPlace,
    required this.reviewsApiClient,
    required this.videoControllerFactory,
    required this.externalUrlLauncher,
    required this.favoritePlaceIds,
    required this.onSaveFavoritePlace,
    required this.onToggleFavoritePlace,
    required this.onFocusPlaceOnMap,
    required this.onClearTargetPlace,
    required this.onGoHome,
  });

  final bool isActive;
  final DestinationSummary activeDestination;
  final PlaceTarget? targetPlace;
  final PlaceReviewsApiClient? reviewsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final ExternalUrlLauncher? externalUrlLauncher;
  final Set<String> favoritePlaceIds;
  final Future<bool> Function(FavoritePlace place) onSaveFavoritePlace;
  final Future<bool> Function(FavoritePlace place) onToggleFavoritePlace;
  final ValueChanged<PlaceSummary> onFocusPlaceOnMap;
  final VoidCallback onClearTargetPlace;
  final VoidCallback onGoHome;

  @override
  Widget build(BuildContext context) {
    final target = targetPlace;
    final client = reviewsApiClient;

    if (client != null) {
      final headerTitle = target != null
          ? 'Video Review • ${target.placeName}'
          : 'Video Review • ${activeDestination.name}';

      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(title: Text(headerTitle)),
        body: ReviewVideoFeed(
          isActive: isActive,
          placeId: target?.placeId,
          placeName: target?.placeName,
          fallbackPlace: target?.place,
          destinationId: activeDestination.destinationId,
          destinationName: activeDestination.name,
          favoritePlaceIds: favoritePlaceIds,
          onSaveFavoritePlace: onSaveFavoritePlace,
          onToggleFavoritePlace: onToggleFavoritePlace,
          onFocusPlaceOnMap: onFocusPlaceOnMap,
          onClearPlaceFilter: target != null ? onClearTargetPlace : null,
          reviewsApiClient: client,
          controllerFactory: videoControllerFactory,
          externalUrlLauncher: externalUrlLauncher,
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Video Review')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            child: LottieStateView(
              state: LottieVisualState.empty,
              title: 'Video Review theo điểm đến',
              subtitle: 'Cần kết nối mạng để xem Video Review theo điểm đến.',
              action: FilledButton.icon(
                onPressed: onGoHome,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Về Trang chủ'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
