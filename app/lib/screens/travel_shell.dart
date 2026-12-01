import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/screens/explore_tab_screen.dart';
import 'package:travelapp/screens/itinerary_planner_screen.dart';
import 'package:travelapp/screens/map_tab_screen.dart';
import 'package:travelapp/screens/saved_itineraries_screen.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';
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
  });

  final ItineraryApiClient apiClient;
  final PlaceReviewsApiClient? reviewsApiClient;
  final DestinationsApiClient? destinationsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final ItinerarySnapshotStore? snapshotStore;
  final FavoritePlacesStore? favoritePlacesStore;

  @override
  State<TravelShell> createState() => _TravelShellState();
}

class _TravelShellState extends State<TravelShell> {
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
      _favoritePlaceIds =
          Set.unmodifiable(favorites.map((item) => item.placeId));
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
        backgroundColor: Colors.transparent,
        body: IndexedStack(
          index: _selectedTab.index,
          children: [
            TickerMode(
              enabled: _selectedTab == TravelTab.home,
              child: ItineraryPlannerScreen(
                apiClient: widget.apiClient,
                reviewsApiClient: widget.reviewsApiClient,
                destinationsApiClient: widget.destinationsApiClient,
                videoControllerFactory: widget.videoControllerFactory,
                snapshotStore: _snapshotStore,
                favoritePlacesStore: _favoritePlacesStore,
                favoritePlaceIds: _favoritePlaceIds,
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
            TickerMode(
              enabled: _selectedTab == TravelTab.video,
              child: _ShellVideoTab(
                isActive: _selectedTab == TravelTab.video,
                activeItinerary: _activeItinerary,
                targetPlace: _videoTargetPlace,
                reviewsApiClient: _reviewsClient,
                videoControllerFactory: widget.videoControllerFactory,
                onGoHome: () => _selectTab(TravelTab.home),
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
                onFocusPlaceOnMap: (destinationId, place) {
                  setState(() {
                    _activeDestinationId = destinationId;
                    _focusedMapPlace = place;
                    _mapFocusVersion += 1;
                    _selectedTab = TravelTab.map;
                  });
                },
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
            child: LiquidGlassBottomBar(
              selectedTab: _selectedTab,
              onSelectTab: _selectTab,
              savedCount: _savedCount,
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
    required this.activeItinerary,
    required this.targetPlace,
    required this.reviewsApiClient,
    required this.videoControllerFactory,
    required this.onGoHome,
  });

  final bool isActive;
  final Itinerary? activeItinerary;
  final PlaceTarget? targetPlace;
  final PlaceReviewsApiClient? reviewsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final VoidCallback onGoHome;

  PlaceTarget? _resolvePlaceTarget() {
    if (targetPlace != null) return targetPlace;
    final itinerary = activeItinerary;
    if (itinerary == null) return null;
    for (final day in itinerary.days) {
      for (final item in day.items) {
        if (item.reviewSummary != null) {
          return PlaceTarget(placeId: item.placeId, placeName: item.name);
        }
      }
    }
    for (final day in itinerary.days) {
      if (day.items.isNotEmpty) {
        final item = day.items.first;
        return PlaceTarget(placeId: item.placeId, placeName: item.name);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final target = _resolvePlaceTarget();
    final client = reviewsApiClient;

    if (isActive && target != null && client != null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text('Video Review • ${target.placeName}'),
        ),
        body: ReviewVideoFeed(
          key: ValueKey('shell-video-${target.placeId}'),
          placeId: target.placeId,
          placeName: target.placeName,
          reviewsApiClient: client,
          controllerFactory: videoControllerFactory,
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Video Review')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            child: LottieStateView(
              state: LottieVisualState.empty,
              title: 'Video Review theo Destination',
              subtitle:
                  'Tạo Itinerary ở Trang chủ để xem Review và link nguồn gốc của từng Place.',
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
