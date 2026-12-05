import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/external_url_launcher.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/review_video_controller.dart';
import 'package:travelapp/theme/app_motion.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/place_summary_widgets.dart';
import 'package:travelapp/widgets/source_link_helper.dart';

class ReviewVideoFeed extends StatefulWidget {
  const ReviewVideoFeed({
    super.key,
    this.placeId,
    this.placeName,
    this.fallbackPlace,
    this.destinationId,
    this.destinationName,
    required this.reviewsApiClient,
    this.controllerFactory,
    this.externalUrlLauncher,
    this.favoritePlaceIds = const {},
    this.onSaveFavoritePlace,
    this.onToggleFavoritePlace,
    this.onFocusPlaceOnMap,
    this.pageSize = 5,
    this.isActive = true,
    this.onClearPlaceFilter,
  }) : assert(placeId != null || destinationId != null);

  final String? placeId;
  final String? placeName;
  final PlaceSummary? fallbackPlace;
  final String? destinationId;
  final String? destinationName;
  final PlaceReviewsApiClient reviewsApiClient;
  final ReviewVideoControllerFactory? controllerFactory;
  final ExternalUrlLauncher? externalUrlLauncher;
  final Set<String> favoritePlaceIds;
  final Future<bool> Function(FavoritePlace place)? onSaveFavoritePlace;
  final Future<bool> Function(FavoritePlace place)? onToggleFavoritePlace;
  final ValueChanged<PlaceSummary>? onFocusPlaceOnMap;
  final int pageSize;
  final bool isActive;
  final VoidCallback? onClearPlaceFilter;

  @override
  State<ReviewVideoFeed> createState() => _ReviewVideoFeedState();
}

class _ReviewVideoFeedState extends State<ReviewVideoFeed>
    with SingleTickerProviderStateMixin {
  static const String _networkDisclaimer =
      'Video Review cần kết nối mạng — không đảm bảo xem offline';
  static const int _prefetchThreshold = 2;

  late final PageController _pageController;
  late final ReviewVideoControllerFactory _controllerFactory;
  late final AnimationController _heartBurstController;
  Timer? _reducedMotionHeartTimer;

  final List<ReviewFeedItem> _items = [];
  bool _hasRequestedInitial = false;
  bool _isInitialLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  bool _requiresNetwork = true;
  int _totalCount = 0;
  int _activeIndex = 0;
  int _loadGeneration = 0;
  bool _showHeartBurst = false;
  int _heartBurstPageIndex = -1;
  String? _feedError;
  String? _loadMoreError;
  ReviewVideoSurfaceController? _activeController;

  bool get _isSinglePlaceMode => widget.placeId != null;

  String get _emptySubjectLabel {
    if (_isSinglePlaceMode) {
      return widget.placeName ?? widget.placeId!;
    }
    return widget.destinationName ?? widget.destinationId!;
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _controllerFactory =
        widget.controllerFactory ?? const DefaultReviewVideoControllerFactory();
    _heartBurstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _showHeartBurst = false);
        }
      });
    if (widget.isActive) {
      _loadInitialPage();
    }
  }

  @override
  void didUpdateWidget(covariant ReviewVideoFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    final targetChanged = widget.placeId != oldWidget.placeId ||
        widget.destinationId != oldWidget.destinationId;

    if (targetChanged) {
      _loadGeneration += 1;
      _disposeActiveController();
      setState(() {
        _items.clear();
        _hasRequestedInitial = false;
        _isInitialLoading = false;
        _isLoadingMore = false;
        _hasMore = false;
        _totalCount = 0;
        _activeIndex = 0;
        _feedError = null;
        _loadMoreError = null;
      });
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      if (widget.isActive) {
        _loadInitialPage();
      }
      return;
    }

    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        if (!_hasRequestedInitial || (_items.isEmpty && _feedError != null)) {
          _loadInitialPage();
        } else if (_items.isNotEmpty && _activeController == null) {
          _activateControllerForIndex(_activeIndex);
        }
      } else {
        _disposeActiveController();
      }
    }
  }

  @override
  void dispose() {
    _reducedMotionHeartTimer?.cancel();
    _heartBurstController.dispose();
    _disposeActiveController();
    _pageController.dispose();
    super.dispose();
  }

  void _disposeActiveController() {
    final controller = _activeController;
    _activeController = null;
    controller?.dispose();
  }

  Future<({List<ReviewFeedItem> items, int totalCount, bool hasMore, bool requiresNetwork})>
      _fetchPage({required int offset}) async {
    if (_isSinglePlaceMode) {
      final page = await widget.reviewsApiClient.fetchPlaceReviews(
        widget.placeId!,
        offset: offset,
        limit: widget.pageSize,
      );
      return (
        items: page.items,
        totalCount: page.totalCount,
        hasMore: page.hasMore,
        requiresNetwork: page.requiresNetwork,
      );
    }

    final page = await widget.reviewsApiClient.fetchDestinationReviews(
      widget.destinationId!,
      offset: offset,
      limit: widget.pageSize,
    );
    return (
      items: page.items,
      totalCount: page.totalCount,
      hasMore: page.hasMore,
      requiresNetwork: page.requiresNetwork,
    );
  }

  Future<void> _loadInitialPage() async {
    final generation = ++_loadGeneration;
    _hasRequestedInitial = true;
    setState(() {
      _isInitialLoading = true;
      _feedError = null;
      _loadMoreError = null;
    });

    try {
      final page = await _fetchPage(offset: 0);
      if (!mounted || generation != _loadGeneration) return;

      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _totalCount = page.totalCount;
        _hasMore = page.hasMore;
        _requiresNetwork = page.requiresNetwork;
        _isInitialLoading = false;
        _activeIndex = 0;
      });

      if (widget.isActive && _items.isNotEmpty) {
        _activateControllerForIndex(0);
      }
      if (_hasMore && !_isLoadingMore && _items.length <= 1) {
        _loadNextPage();
      }
    } catch (err) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isInitialLoading = false;
        _feedError = err.toString();
      });
    }
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore || !_hasMore) return;
    final generation = _loadGeneration;
    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });

    try {
      final page = await _fetchPage(offset: _items.length);
      if (!mounted || generation != _loadGeneration) return;

      final existingIds = _items.map((item) => item.reviewId).toSet();
      final freshItems = page.items
          .where((item) => !existingIds.contains(item.reviewId))
          .toList();

      setState(() {
        _items.addAll(freshItems);
        _totalCount = page.totalCount;
        _hasMore = page.hasMore;
        _requiresNetwork = page.requiresNetwork;
        _isLoadingMore = false;
      });
    } catch (err) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoadingMore = false;
        _loadMoreError = err.toString();
      });
    }
  }

  void _maybePrefetchNextPage(int index) {
    if (_hasMore &&
        !_isLoadingMore &&
        index >= _items.length - _prefetchThreshold) {
      _loadNextPage();
    }
  }

  void _activateControllerForIndex(int index) {
    if (!widget.isActive || index < 0 || index >= _items.length) return;
    _disposeActiveController();

    final playbackUrl = _playbackUrl(_items[index]);
    if (playbackUrl == null) {
      setState(() {
        _activeIndex = index;
      });
      return;
    }

    final controller = _controllerFactory.create(playbackUrl);
    setState(() {
      _activeIndex = index;
      _activeController = controller;
    });
    // Every Review starts muted so the feed never blasts sound unexpectedly.
    controller.setMuted(true);
    controller.initialize();
  }

  /// TikTok Reviews play through the official Embed Player; others use their stream.
  String? _playbackUrl(ReviewFeedItem item) {
    final embedUrl =
        item.embedId == null ? null : tiktokEmbedPlayerUrl(item.embedId!);
    final streamUrl = item.videoStreamUrl?.trim();
    return embedUrl ?? (streamUrl == null || streamUrl.isEmpty ? null : streamUrl);
  }

  void _onPageChanged(int index) {
    _activateControllerForIndex(index);
    _maybePrefetchNextPage(index);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _buildBody(context),
        Positioned(
          top: 8,
          left: 12,
          right: 12,
          child: _buildTopOverlay(context),
        ),
      ],
    );
  }

  Widget _buildTopOverlay(BuildContext context) {
    final theme = Theme.of(context);
    final showResetChip =
        _isSinglePlaceMode && widget.onClearPlaceFilter != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_requiresNetwork)
          GlassSurface(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            borderRadius: 14,
            child: Row(
              children: [
                Icon(
                  Icons.wifi,
                  size: 16,
                  color: theme.colorScheme.onSurface,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _networkDisclaimer,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (showResetChip) ...[
          const SizedBox(height: 8),
          LiquidGlassCapsule(
            key: const Key('video-reset-destination-chip'),
            onTap: widget.onClearPlaceFilter,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.filter_alt_off_rounded, size: 16),
                const SizedBox(width: 6),
                Text(
                  'Toàn ${widget.destinationName ?? 'điểm đến'}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isInitialLoading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GlassSurface(
            child: const LottieStateView(
              state: LottieVisualState.loading,
              title: 'Đang tải Video Review...',
              subtitle: 'Đang nạp Review kèm nguồn gốc từ máy chủ.',
            ),
          ),
        ),
      );
    }

    if (_feedError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GlassSurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off_rounded, size: 48),
                const SizedBox(height: 12),
                Text(
                  'Không thể tải Video Review — cần kết nối mạng',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  _feedError!,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Phạm vi offline chỉ hỗ trợ lịch trình đã lưu trên thiết bị; hãy kết nối mạng để tải video hoặc xem link nguồn trong lịch trình.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _loadInitialPage,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GlassSurface(
            child: LottieStateView(
              state: LottieVisualState.empty,
              title: 'Chưa có Video Review cho $_emptySubjectLabel.',
              subtitle: _isSinglePlaceMode && widget.onClearPlaceFilter != null
                  ? 'Thử chuyển sang xem toàn điểm đến.'
                  : null,
              action: _isSinglePlaceMode && widget.onClearPlaceFilter != null
                  ? FilledButton.icon(
                      onPressed: widget.onClearPlaceFilter,
                      icon: const Icon(Icons.explore_outlined),
                      label: Text(
                        'Xem toàn ${widget.destinationName ?? 'điểm đến'}',
                      ),
                    )
                  : null,
            ),
          ),
        ),
      );
    }

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _pageController,
          scrollDirection: Axis.vertical,
          itemCount: _items.length,
          onPageChanged: _onPageChanged,
          itemBuilder: (context, index) {
            return _buildPage(context, index, _items[index]);
          },
        ),
        if (_isLoadingMore)
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            child: const LinearProgressIndicator(minHeight: 2),
          ),
        if (_loadMoreError != null && _hasMore && !_isLoadingMore)
          Positioned(
            left: 14,
            bottom: 4 + bottomInset,
            child: LiquidGlassCapsule(
              onTap: _loadNextPage,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: const Text(
                'Lỗi tải thêm • Thử lại',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }

  String _formatPlaceMetadata(ReviewFeedItem item) {
    final parts = <String>[
      if (item.placeType != null) item.placeType!.displayLabel,
      if (item.placeId != null)
        placePriceLabel(item.budgetTier, item.estCost, item.estCost, 'VND'),
    ];
    return parts.join(' • ');
  }

  PlaceSummary? _resolvePlace(ReviewFeedItem item) {
    return item.resolvePlaceSummary(
      fallbackPlace: widget.fallbackPlace,
      fallbackPlaceId: widget.placeId,
      fallbackPlaceName: widget.placeName,
    );
  }

  FavoritePlace? _resolveFavoritePlace(ReviewFeedItem item) {
    final summary = _resolvePlace(item);
    if (summary == null) return null;
    return FavoritePlace.fromPlaceSummary(
      summary,
      destinationName: widget.destinationName,
    );
  }

  void _triggerHeartBurst(int index) {
    HapticFeedback.lightImpact();
    _reducedMotionHeartTimer?.cancel();
    final reducedMotion = AppMotion.isReducedMotion(context);
    setState(() {
      _showHeartBurst = true;
      _heartBurstPageIndex = index;
    });

    if (reducedMotion) {
      _heartBurstController.value = 1.0;
      _reducedMotionHeartTimer = Timer(const Duration(milliseconds: 350), () {
        if (mounted) {
          setState(() => _showHeartBurst = false);
        }
      });
    } else {
      _heartBurstController.forward(from: 0.0);
    }
  }

  Future<void> _handleDoubleTapCard(int index, ReviewFeedItem item) async {
    _triggerHeartBurst(index);
    final favorite = _resolveFavoritePlace(item);
    final saveCallback = widget.onSaveFavoritePlace;
    if (favorite != null && saveCallback != null) {
      await saveCallback(favorite);
    }
  }

  void _toggleActivePlayback() {
    final controller = _activeController;
    if (controller == null ||
        controller.state != ReviewVideoPlaybackState.ready) {
      return;
    }
    if (controller.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
  }

  Future<void> _handleRailFavoriteTap(ReviewFeedItem item) async {
    final favorite = _resolveFavoritePlace(item);
    final toggleCallback = widget.onToggleFavoritePlace;
    if (favorite == null || toggleCallback == null) return;
    HapticFeedback.lightImpact();
    await toggleCallback(favorite);
  }

  Widget _buildHeartBurstOverlay(BuildContext context) {
    final reducedMotion = AppMotion.isReducedMotion(context);
    const heartIcon = Icon(
      Icons.favorite_rounded,
      key: Key('video-heart-burst'),
      size: 86,
      color: Color(0xFFFB7185),
    );

    if (reducedMotion) {
      return const IgnorePointer(
        child: Center(child: heartIcon),
      );
    }

    final scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.55, end: 1.18)
            .chain(CurveTween(curve: AppMotion.decelerateCurve)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.18, end: 1.0)
            .chain(CurveTween(curve: AppMotion.standardCurve)),
        weight: 55,
      ),
    ]).animate(_heartBurstController);

    final opacityAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: AppMotion.decelerateCurve)),
        weight: 25,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: AppMotion.accelerateCurve)),
        weight: 35,
      ),
    ]).animate(_heartBurstController);

    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: _heartBurstController,
          builder: (context, child) {
            return Opacity(
              opacity: opacityAnim.value,
              child: Transform.scale(
                scale: scaleAnim.value,
                child: child,
              ),
            );
          },
          child: heartIcon,
        ),
      ),
    );
  }

  Widget _buildPoster(BuildContext context, int index, ReviewFeedItem item) {
    final theme = Theme.of(context);
    return DecoratedBox(
      key: Key('video-poster-$index'),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1E34), Color(0xFF3B1F4A), Color(0xFF050D1A)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.play_circle_fill_rounded,
              size: 64,
              color: Colors.white70,
            ),
            const SizedBox(height: 8),
            Text(
              item.embedId != null ? 'Video TikTok' : 'Video Review',
              style: theme.textTheme.labelLarge?.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(BuildContext context, int index, ReviewFeedItem item) {
    final isPlayable = _playbackUrl(item) != null;
    final isActive = index == _activeIndex && _activeController != null;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Real TikTok Reviews may lack an oEmbed thumbnail: show a designed poster, not a blank.
    final poster = isPlayable ? _buildPoster(context, index, item) : null;
    final thumbnail = item.thumbnailUrl == null
        ? poster
        : Image.network(
            item.thumbnailUrl!,
            key: Key('video-thumbnail-$index'),
            fit: BoxFit.cover,
            color: Colors.black.withValues(alpha: 0.35),
            colorBlendMode: BlendMode.darken,
            errorBuilder: (_, _, _) => poster ?? const SizedBox.shrink(),
          );

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            key: Key('video-card-gesture-surface-$index'),
            behavior: HitTestBehavior.opaque,
            onDoubleTap: () => _handleDoubleTapCard(index, item),
            onTap: isPlayable && isActive ? _toggleActivePlayback : null,
            child: DecoratedBox(
              decoration: !isPlayable
                  ? const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF050D1A),
                          Color(0xFF0B1E34),
                          Color(0xFF172554),
                        ],
                      ),
                    )
                  : const BoxDecoration(color: Color(0xFF050D1A)),
              child: isPlayable && isActive
                  // Thumbnail stays underneath as the poster while the player loads.
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        ?thumbnail,
                        _buildActiveVideoArea(
                          context,
                          _activeController!,
                          item,
                          bottomInset,
                        ),
                      ],
                    )
                  : thumbnail,
            ),
          ),
        ),
        if (!isPlayable)
          Positioned(
            top: 112,
            left: 24,
            right: 88,
            child: _buildRichStoryCard(context, item),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              height: 280 + bottomInset,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.65),
                    Colors.black.withValues(alpha: 0.88),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
        ),
        if (_showHeartBurst && _heartBurstPageIndex == index)
          Positioned.fill(
            child: _buildHeartBurstOverlay(context),
          ),
        Positioned(
          left: 14,
          right: 84,
          bottom: (isPlayable ? 14 : 18) + bottomInset,
          child: _buildBottomInfoOverlay(context, index, item),
        ),
        Positioned(
          right: 12,
          bottom: (isPlayable ? 18 : 22) + bottomInset,
          child: _buildActionRail(context, index, item, isPlayable, isActive),
        ),
      ],
    );
  }

  Widget _buildBottomInfoOverlay(
    BuildContext context,
    int index,
    ReviewFeedItem item,
  ) {
    final resolvedPlaceName = item.placeName ?? widget.placeName;
    final placeMetaText = _formatPlaceMetadata(item);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (resolvedPlaceName != null) ...[
          Text(
            resolvedPlaceName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (placeMetaText.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              placeMetaText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFBAE6FD),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 6),
        ],
        if (item.isSample) ...[
          const SampleDataPill(),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                'Nguồn: ${item.attribution}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            VerificationStatusPill(status: item.verificationStatus),
            const SizedBox(width: 8),
            Text(
              '${index + 1}/$_totalCount',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (item.cleanedSummary.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            item.cleanedSummary,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              height: 1.3,
            ),
          ),
        ],
        if (item.caption != null) ...[
          const SizedBox(height: 6),
          Text(
            item.caption!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              height: 1.3,
            ),
          ),
        ],
        if (item.highlightedFoods.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Món nổi bật: ${item.highlightedFoods.join(', ')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFFFEDD5),
              fontSize: 12,
            ),
          ),
        ],
        if (item.costTips.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            'Tip chi phí: ${item.costTips.join(' • ')}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
        ],
        if (!item.isSample) ...[
          const SizedBox(height: 6),
          _withCuratorNote(
            key: Key('video-curator-note-$index'),
            note: item.curatorNote,
            noteStyle: const TextStyle(color: Colors.white, fontSize: 12.5),
            titleStyle: const TextStyle(
              color: Color(0xFFFDE68A),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
            link: InkWell(
              onTap: () => copySourceUrlWithFeedback(context, item.sourceUrl),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  item.sourceUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF7DD3FC),
                    fontSize: 12,
                    decoration: TextDecoration.underline,
                    decorationColor: Color(0xFF7DD3FC),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActionRail(
    BuildContext context,
    int index,
    ReviewFeedItem item,
    bool isPlayable,
    bool isActive,
  ) {
    final controller = isActive ? _activeController : null;
    final resolvedPlace = _resolvePlace(item);
    final isFavorite = resolvedPlace != null &&
        widget.favoritePlaceIds.contains(resolvedPlace.placeId);

    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isPlayable && controller != null)
            AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                if (controller.state != ReviewVideoPlaybackState.ready) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _RailActionButton(
                    buttonKey: const Key('video-mute-toggle'),
                    icon: controller.isMuted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    label: controller.isMuted ? 'Bật tiếng' : 'Tắt tiếng',
                    onTap: controller.toggleMute,
                  ),
                );
              },
            ),
          if (resolvedPlace != null && widget.onToggleFavoritePlace != null) ...[
            _RailActionButton(
              buttonKey: Key('video-favorite-button-$index'),
              icon: isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              iconColor: isFavorite ? const Color(0xFFFB7185) : null,
              label: isFavorite ? 'Đã thích' : 'Lưu địa điểm',
              semanticsLabel:
                  isFavorite ? 'Bỏ lưu địa điểm khỏi Đã lưu' : 'Lưu địa điểm',
              isToggled: isFavorite,
              onTap: () => _handleRailFavoriteTap(item),
            ),
            const SizedBox(height: 8),
          ],
          if (resolvedPlace != null && widget.onFocusPlaceOnMap != null) ...[
            _RailActionButton(
              buttonKey: Key('video-map-jump-button-$index'),
              icon: Icons.map_outlined,
              label: 'Xem Bản đồ',
              semanticsLabel: 'Xem trên Bản đồ',
              onTap: () => widget.onFocusPlaceOnMap!(resolvedPlace),
            ),
            const SizedBox(height: 8),
          ],
          _RailActionButton(
            buttonKey: Key('video-detail-sheet-button-$index'),
            icon: Icons.article_outlined,
            label: 'Chi tiết',
            semanticsLabel: 'Chi tiết Review',
            onTap: () => _showReviewDetailSheet(context, item),
          ),
          if (!item.isSample) ...[
            const SizedBox(height: 8),
            _RailActionButton(
              buttonKey: Key('video-open-source-button-$index'),
              icon: Icons.open_in_new_rounded,
              label: 'Mở gốc',
              semanticsLabel: 'Mở video gốc',
              onTap: () => openSourceUrlWithFallback(
                context,
                item.sourceUrl,
                externalUrlLauncher: widget.externalUrlLauncher,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRichStoryCard(
    BuildContext context,
    ReviewFeedItem item,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.ondemand_video_outlined,
                size: 40,
                color: Color(0xFF7DD3FC),
              ),
              const SizedBox(height: 10),
              Text(
                item.isSample
                    ? '$sampleDataLabel — không có video gốc'
                    : 'Link video gốc (cần mạng để mở)',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                item.attribution,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        if (!item.isSample) ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.tonalIcon(
              key: const Key('video-rich-card-open-source'),
              onPressed: () => openSourceUrlWithFallback(
                context,
                item.sourceUrl,
                externalUrlLauncher: widget.externalUrlLauncher,
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Mở video gốc'),
            ),
            OutlinedButton.icon(
              key: const Key('video-rich-card-copy-source'),
              onPressed: () => copySourceUrlWithFeedback(context, item.sourceUrl),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF7DD3FC)),
              ),
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Sao chép link video gốc'),
            ),
          ],
        ),
        ],
      ],
    );
  }

  Widget _buildActiveVideoArea(
    BuildContext context,
    ReviewVideoSurfaceController controller,
    ReviewFeedItem item,
    double bottomInset,
  ) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        switch (controller.state) {
          case ReviewVideoPlaybackState.idle:
          case ReviewVideoPlaybackState.loading:
            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          case ReviewVideoPlaybackState.ready:
            return Stack(
              fit: StackFit.expand,
              children: [
                SizedBox.expand(
                  key: const Key('video-stage-tap-target'),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: controller.buildVideoSurface(context),
                      ),
                      if (!controller.isPlaying)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: const BoxDecoration(
                            color: Colors.black45,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 48,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottomInset,
                  child: LinearProgressIndicator(
                    key: const Key('video-playback-progress'),
                    value: controller.progress,
                    minHeight: 3,
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF38BDF8),
                    ),
                  ),
                ),
              ],
            );
          case ReviewVideoPlaybackState.networkError:
            if (item.embedId != null) {
              // Offline or player error: fall back to the Rich Story Card (ADR-0006).
              return Padding(
                padding: const EdgeInsets.fromLTRB(24, 112, 88, 0),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: _buildRichStoryCard(context, item),
                ),
              );
            }
            return Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 84, 84, 180 + bottomInset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      size: 44,
                      color: Colors.white70,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Cần kết nối mạng để phát Video Review',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (controller.errorMessage != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        controller.errorMessage!,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => _activateControllerForIndex(_activeIndex),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
        }
      },
    );
  }

  Future<void> _showReviewDetailSheet(
    BuildContext context,
    ReviewFeedItem item,
  ) async {
    final resolvedPlaceName = item.placeName ?? widget.placeName;
    final placeMetaText = _formatPlaceMetadata(item);
    final messenger = ScaffoldMessenger.maybeOf(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final mediaHeight = MediaQuery.sizeOf(sheetContext).height;
        final maxSheetHeight = mediaHeight > 0 ? mediaHeight * 0.72 : 520.0;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: GlassSurface(
              key: const Key('review-detail-glass-sheet'),
              borderRadius: 24,
              blurSigma: 18,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxSheetHeight),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              resolvedPlaceName ?? 'Chi tiết Review',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          VerificationStatusPill(status: item.verificationStatus),
                        ],
                      ),
                      if (placeMetaText.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          placeMetaText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (item.cleanedSummary.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          item.cleanedSummary,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                      if (item.caption != null) ...[
                        const SizedBox(height: 12),
                        Text(item.caption!, style: theme.textTheme.bodyMedium),
                      ],
                      if (item.highlightedFoods.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _DetailBulletSection(
                          title: 'Món nổi bật',
                          items: item.highlightedFoods,
                        ),
                      ],
                      if (item.costTips.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _DetailBulletSection(
                          title: 'Tip chi phí',
                          items: item.costTips,
                        ),
                      ],
                      if (item.experienceNotes.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _DetailBulletSection(
                          title: 'Ghi chú trải nghiệm',
                          items: item.experienceNotes,
                        ),
                      ],
                      const SizedBox(height: 14),
                      Text(
                        'Nguồn: ${item.attribution}',
                        style: theme.textTheme.labelLarge,
                      ),
                      if (item.isSample) ...[
                        const SizedBox(height: 4),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: SampleDataPill(),
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        _withCuratorNote(
                          key: const Key('review-detail-curator-note'),
                          note: item.curatorNote,
                          noteStyle: theme.textTheme.bodyMedium,
                          titleStyle: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          link: InkWell(
                            onTap: () => copySourceUrlWithFeedback(
                              sheetContext,
                              item.sourceUrl,
                              messenger: messenger,
                            ),
                            child: Text(
                              item.sourceUrl,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Wrap (not Row+Expanded) so a narrow sheet moves a
                        // button to the next run instead of breaking its label.
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              key: const Key('review-detail-copy-source'),
                              onPressed: () =>
                                  copyAttributionAndSourceWithFeedback(
                                sheetContext,
                                item.attribution,
                                item.sourceUrl,
                                messenger: messenger,
                              ),
                              icon: const Icon(Icons.copy, size: 16),
                              label: const Text('Sao chép nguồn'),
                            ),
                            FilledButton.tonalIcon(
                              key: const Key('review-detail-open-source'),
                              onPressed: () => openSourceUrlWithFallback(
                                sheetContext,
                                item.sourceUrl,
                                externalUrlLauncher: widget.externalUrlLauncher,
                                messenger: messenger,
                              ),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                              ),
                              label: const Text('Mở video gốc'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Wraps the original [link] with the curator's "Ghi chú của TravelApp" in a
/// visually separate box, so the note never appears without its source (ADR-0006).
Widget _withCuratorNote({
  required Key key,
  required String? note,
  required Widget link,
  TextStyle? noteStyle,
  TextStyle? titleStyle,
}) {
  if (note == null) return link;
  return Container(
    key: key,
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFFFDE68A).withValues(alpha: 0.14),
      border: const Border(
        left: BorderSide(color: Color(0xFFFDE68A), width: 3),
      ),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Ghi chú của TravelApp', style: titleStyle),
        const SizedBox(height: 4),
        Text(note, style: noteStyle),
        const SizedBox(height: 6),
        link,
      ],
    ),
  );
}

class _RailActionButton extends StatelessWidget {
  const _RailActionButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
    this.semanticsLabel,
    this.isToggled,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  final String? semanticsLabel;
  final bool? isToggled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: isToggled,
      label: semanticsLabel ?? label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidGlassCapsule(
            key: buttonKey,
            onTap: onTap,
            padding: const EdgeInsets.all(10),
            child: Icon(icon, size: 22, color: iconColor),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailBulletSection extends StatelessWidget {
  const _DetailBulletSection({
    required this.title,
    required this.items,
  });

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        for (final entry in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('• ', style: theme.textTheme.bodyMedium),
                Expanded(
                  child: Text(entry, style: theme.textTheme.bodyMedium),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
