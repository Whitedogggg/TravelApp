import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/staggered_entrance.dart';

class SavedItinerariesScreen extends StatefulWidget {
  const SavedItinerariesScreen({
    super.key,
    required this.snapshotStore,
    this.favoritePlacesStore,
    this.onSelectSnapshot,
    this.onSnapshotsChanged,
    this.onFavoritesChanged,
    this.refreshVersion = 0,
    this.embeddedInShell = false,
  });

  final ItinerarySnapshotStore snapshotStore;
  final FavoritePlacesStore? favoritePlacesStore;
  final ValueChanged<SavedItinerarySnapshot>? onSelectSnapshot;
  final VoidCallback? onSnapshotsChanged;
  final VoidCallback? onFavoritesChanged;
  final int refreshVersion;
  final bool embeddedInShell;

  @override
  State<SavedItinerariesScreen> createState() => _SavedItinerariesScreenState();
}

class _SavedItinerariesScreenState extends State<SavedItinerariesScreen> {
  List<SavedItinerarySnapshot> _snapshots = const [];
  List<FavoritePlace> _favorites = const [];
  bool _isLoading = true;
  String? _errorMessage;
  FavoritePlacesStore? _fallbackFavoritePlacesStore;

  FavoritePlacesStore get _favoriteStore =>
      widget.favoritePlacesStore ??
      (_fallbackFavoritePlacesStore ??= SharedPreferencesFavoritePlacesStore());

  @override
  void initState() {
    super.initState();
    _loadSavedItems();
  }

  @override
  void didUpdateWidget(covariant SavedItinerariesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshVersion != oldWidget.refreshVersion) {
      _loadSavedItems();
    }
  }

  Future<void> _loadSavedItems() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      List<SavedItinerarySnapshot> loadedSnapshots = const [];
      try {
        loadedSnapshots = await widget.snapshotStore.listSnapshots();
      } on MissingPluginException {
        loadedSnapshots = const [];
      }

      List<FavoritePlace> loadedFavorites = const [];
      try {
        loadedFavorites = await _favoriteStore.listFavorites();
      } on MissingPluginException {
        loadedFavorites = const [];
      }

      if (!mounted) return;
      setState(() {
        _snapshots = loadedSnapshots;
        _favorites = loadedFavorites;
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

  Future<void> _deleteSnapshot(String snapshotId) async {
    await widget.snapshotStore.deleteSnapshot(snapshotId);
    await _loadSavedItems();
    widget.onSnapshotsChanged?.call();
  }

  Future<void> _removeFavorite(String placeId) async {
    await _favoriteStore.removeFavorite(placeId);
    await _loadSavedItems();
    widget.onFavoritesChanged?.call();
  }

  void _handleOpenSnapshot(SavedItinerarySnapshot snapshot) {
    final callback = widget.onSelectSnapshot;
    if (callback != null) {
      callback(snapshot);
      return;
    }
    Navigator.of(context).pop(snapshot);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: widget.embeddedInShell ? Colors.transparent : null,
      appBar: AppBar(title: const Text('Itinerary đã lưu (Offline)')),
      body: _isLoading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: GlassSurface(
                  child: LottieStateView(
                    state: LottieVisualState.loading,
                    size: 80,
                    title: 'Đang tải dữ liệu đã lưu offline...',
                  ),
                ),
              ),
            )
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: GlassSurface(child: Text(_errorMessage!)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    StaggeredEntrance(
                      index: 0,
                      child: _buildOfflineBoundaryBanner(theme),
                    ),
                    const SizedBox(height: 16),
                    _buildSectionHeader(
                      theme,
                      title: 'Itinerary đã lưu (${_snapshots.length})',
                      icon: Icons.map_outlined,
                    ),
                    const SizedBox(height: 8),
                    if (_snapshots.isEmpty)
                      StaggeredEntrance(
                        index: 1,
                        child: const GlassSurface(
                          child: LottieStateView(
                            state: LottieVisualState.empty,
                            size: 72,
                            title: 'Chưa có Itinerary nào được lưu offline.',
                            subtitle:
                                'Lưu một Itinerary ở Trang chủ để mở lại khi không có mạng.',
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < _snapshots.length; i++) ...[
                        StaggeredEntrance(
                          index: 1 + i,
                          child: _buildSnapshotCard(theme, _snapshots[i]),
                        ),
                        const SizedBox(height: 10),
                      ],
                    const SizedBox(height: 16),
                    _buildSectionHeader(
                      theme,
                      title: 'Place yêu thích đã lưu (${_favorites.length})',
                      icon: Icons.favorite_outline_rounded,
                    ),
                    const SizedBox(height: 8),
                    if (_favorites.isEmpty)
                      StaggeredEntrance(
                        index: 2 + _snapshots.length,
                        child: const GlassSurface(
                          child: LottieStateView(
                            state: LottieVisualState.empty,
                            size: 72,
                            title:
                                'Chưa có Place yêu thích nào được lưu offline.',
                            subtitle:
                                'Nhấn biểu tượng yêu thích trên Trang chủ để lưu Place dùng khi không có mạng.',
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < _favorites.length; i++) ...[
                        StaggeredEntrance(
                          index: 2 + _snapshots.length + i,
                          child: _buildFavoritePlaceCard(theme, _favorites[i]),
                        ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
    );
  }

  Widget _buildOfflineBoundaryBanner(ThemeData theme) {
    return TintedGlassBanner(
      backgroundColor:
          theme.colorScheme.secondaryContainer.withValues(alpha: 0.75),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.offline_pin_outlined,
            color: theme.colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Các snapshot lưu cục bộ trên thiết bị (không đồng bộ máy chủ trong MVP). '
              'Bạn có thể mở lại Itinerary và xem các Place yêu thích offline mà không gọi AI; '
              'Video Review và dữ liệu trực tiếp cần kết nối mạng.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    ThemeData theme, {
    required String title,
    required IconData icon,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium,
          ),
        ),
      ],
    );
  }

  Widget _buildSnapshotCard(
    ThemeData theme,
    SavedItinerarySnapshot snapshot,
  ) {
    final trip = snapshot.itinerary;
    return GlassSurface(
      padding: const EdgeInsets.all(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _handleOpenSnapshot(snapshot),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${trip.destinationName} • ${trip.daysCount} ngày',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'BudgetMode: ${trip.budgetMode.wireValue} • '
                    '${formatCurrency(trip.totalEstCost, trip.currency)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Đã lưu lúc ${formatSnapshotTimestamp(snapshot.savedAt)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Xoá snapshot',
                  onPressed: () => _deleteSnapshot(snapshot.snapshotId),
                  icon: const Icon(Icons.delete_outline),
                ),
                TextButton(
                  onPressed: () => _handleOpenSnapshot(snapshot),
                  child: const Text('Mở offline'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFavoritePlaceCard(ThemeData theme, FavoritePlace place) {
    final isVerified =
        place.verificationStatus == ReviewVerificationStatus.verified;
    return GlassSurface(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.favorite_rounded,
            color: theme.colorScheme.secondary,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${place.destinationName != null ? '${place.destinationName} • ' : ''}'
                  '${place.placeType.wireValue} • BudgetTier: ${place.budgetTier.wireValue}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  'Khoảng giá: ${formatPriceRange(place.priceMin, place.priceMax, place.currency)} • '
                  '${place.avgDurationMins} phút',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '(${place.lat.toStringAsFixed(4)}, ${place.lng.toStringAsFixed(4)})',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isVerified
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isVerified ? 'Đã kiểm chứng' : 'Chưa kiểm chứng',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isVerified
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Bỏ lưu Place yêu thích',
            onPressed: () => _removeFavorite(place.placeId),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}
