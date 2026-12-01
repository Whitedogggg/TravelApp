import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/screens/itinerary_planner_screen.dart';
import 'package:travelapp/screens/saved_itineraries_screen.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';
import 'package:travelapp/widgets/itinerary_route_map.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/liquid_glass_bottom_bar.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/review_video_feed.dart';
import 'package:travelapp/widgets/staggered_entrance.dart';

/// 5-tab stateful Liquid Glass shell preserving tab state across switches.
class TravelShell extends StatefulWidget {
  const TravelShell({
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
  State<TravelShell> createState() => _TravelShellState();
}

class _TravelShellState extends State<TravelShell> {
  TravelTab _selectedTab = TravelTab.home;
  Itinerary? _activeItinerary;
  SavedItinerarySnapshot? _externalSnapshot;
  String _activeDestinationId = 'da-lat';
  List<DestinationSummary> _destinations =
      ItineraryPlannerScreen.defaultDestinations;
  int _savedCount = 0;
  int _savedRefreshVersion = 0;
  ItinerarySnapshotStore? _fallbackSnapshotStore;

  ItinerarySnapshotStore get _snapshotStore =>
      widget.snapshotStore ??
      (_fallbackSnapshotStore ??= SharedPreferencesItinerarySnapshotStore());

  PlaceReviewsApiClient? get _reviewsClient =>
      widget.reviewsApiClient ??
      (widget.apiClient is PlaceReviewsApiClient
          ? widget.apiClient as PlaceReviewsApiClient
          : null);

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
      // Widget tests without SharedPreferences mock keep count 0.
    } catch (_) {
      // Non-fatal: shell remains usable if local count cannot preload.
    }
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
      _selectedTab = TravelTab.home;
    });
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
                showSavedActionInAppBar: false,
                embeddedInShell: true,
                externalSnapshot: _externalSnapshot,
                externalDestinationId: _activeDestinationId,
                onItineraryChanged: (itinerary) {
                  setState(() {
                    _activeItinerary = itinerary;
                    if (itinerary != null) {
                      _activeDestinationId = itinerary.destinationId;
                    }
                  });
                },
                onDestinationChanged: (destinationId) {
                  setState(() => _activeDestinationId = destinationId);
                },
                onDestinationsLoaded: (destinations) {
                  setState(() => _destinations = destinations);
                },
                onSnapshotsChanged: () {
                  _refreshSavedCount();
                  setState(() => _savedRefreshVersion += 1);
                },
              ),
            ),
            TickerMode(
              enabled: _selectedTab == TravelTab.map,
              child: _ShellMapTab(
                activeItinerary: _activeItinerary,
                onGoHome: () => _selectTab(TravelTab.home),
              ),
            ),
            TickerMode(
              enabled: _selectedTab == TravelTab.video,
              child: _ShellVideoTab(
                isActive: _selectedTab == TravelTab.video,
                activeItinerary: _activeItinerary,
                reviewsApiClient: _reviewsClient,
                videoControllerFactory: widget.videoControllerFactory,
                onGoHome: () => _selectTab(TravelTab.home),
              ),
            ),
            TickerMode(
              enabled: _selectedTab == TravelTab.explore,
              child: _ShellExploreTab(
                destinations: _destinations,
                activeDestinationId: _activeDestinationId,
                onSelectDestination: (destinationId) {
                  setState(() {
                    _activeDestinationId = destinationId;
                    _selectedTab = TravelTab.home;
                  });
                },
              ),
            ),
            TickerMode(
              enabled: _selectedTab == TravelTab.saved,
              child: SavedItinerariesScreen(
                snapshotStore: _snapshotStore,
                embeddedInShell: true,
                refreshVersion: _savedRefreshVersion,
                onSnapshotsChanged: _refreshSavedCount,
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

class _ShellMapTab extends StatelessWidget {
  const _ShellMapTab({
    required this.activeItinerary,
    required this.onGoHome,
  });

  final Itinerary? activeItinerary;
  final VoidCallback onGoHome;

  @override
  Widget build(BuildContext context) {
    final itinerary = activeItinerary;
    final title = itinerary == null
        ? 'Bản đồ Itinerary'
        : 'Bản đồ • ${itinerary.destinationName}';

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(title)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: itinerary != null
            ? SingleChildScrollView(
                child: ItineraryRouteMap(itinerary: itinerary),
              )
            : Center(
                child: GlassSurface(
                  child: LottieStateView(
                    state: LottieVisualState.empty,
                    title: 'Chưa có lộ trình trên Bản đồ',
                    subtitle:
                        'Tạo hoặc mở một Itinerary ở Trang chủ để xem các điểm dừng theo thứ tự.',
                    action: FilledButton.icon(
                      onPressed: onGoHome,
                      icon: const Icon(Icons.home_outlined),
                      label: const Text('Về Trang chủ'),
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
    required this.activeItinerary,
    required this.reviewsApiClient,
    required this.videoControllerFactory,
    required this.onGoHome,
  });

  final bool isActive;
  final Itinerary? activeItinerary;
  final PlaceReviewsApiClient? reviewsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final VoidCallback onGoHome;

  ItineraryItem? _firstPlaceItem(Itinerary? itinerary) {
    if (itinerary == null) return null;
    for (final day in itinerary.days) {
      for (final item in day.items) {
        if (item.reviewSummary != null) return item;
      }
    }
    for (final day in itinerary.days) {
      if (day.items.isNotEmpty) return day.items.first;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final placeItem = _firstPlaceItem(activeItinerary);
    final client = reviewsApiClient;

    if (isActive && placeItem != null && client != null) {
      return ReviewVideoFeed(
        placeId: placeItem.placeId,
        placeName: placeItem.name,
        reviewsApiClient: client,
        controllerFactory: videoControllerFactory,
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

class _ShellExploreTab extends StatelessWidget {
  const _ShellExploreTab({
    required this.destinations,
    required this.activeDestinationId,
    required this.onSelectDestination,
  });

  final List<DestinationSummary> destinations;
  final String activeDestinationId;
  final ValueChanged<String> onSelectDestination;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Khám phá Destination')),
      body: destinations.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: GlassSurface(
                  child: LottieStateView(
                    state: LottieVisualState.empty,
                    title: 'Danh sách Destination khả dụng offline',
                    subtitle:
                        'Kết nối mạng để tải thêm Destination và Place đã lập chỉ mục trên toàn Việt Nam.',
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: destinations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final dest = destinations[index];
                final isSelected = dest.destinationId == activeDestinationId;
                return StaggeredEntrance(
                  index: index,
                  child: GlassSurface(
                    padding: const EdgeInsets.all(12),
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.place_outlined,
                        color: isSelected
                            ? theme.colorScheme.secondary
                            : theme.colorScheme.tertiary,
                      ),
                      title: Text(dest.name),
                      subtitle: Text(
                        '${dest.province} • ${dest.placeCount} Place',
                      ),
                      trailing: TextButton(
                        onPressed: () =>
                            onSelectDestination(dest.destinationId),
                        child: const Text('Chọn'),
                      ),
                      onTap: () => onSelectDestination(dest.destinationId),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
