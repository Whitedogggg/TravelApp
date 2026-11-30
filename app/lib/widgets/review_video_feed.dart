import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/review_video_controller.dart';
import 'package:travelapp/widgets/source_link_helper.dart';

class ReviewVideoFeed extends StatefulWidget {
  const ReviewVideoFeed({
    super.key,
    required this.placeId,
    required this.placeName,
    required this.reviewsApiClient,
    this.controllerFactory,
    this.pageSize = 5,
  });

  final String placeId;
  final String placeName;
  final PlaceReviewsApiClient reviewsApiClient;
  final ReviewVideoControllerFactory? controllerFactory;
  final int pageSize;

  @override
  State<ReviewVideoFeed> createState() => _ReviewVideoFeedState();
}

class _ReviewVideoFeedState extends State<ReviewVideoFeed> {
  static const String _networkDisclaimer =
      'Video Review cần kết nối mạng — không đảm bảo xem offline';
  static const int _prefetchThreshold = 2;

  late final PageController _pageController;
  late final ReviewVideoControllerFactory _controllerFactory;

  final List<ReviewFeedItem> _items = [];
  bool _isInitialLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  bool _requiresNetwork = true;
  int _totalCount = 0;
  int _activeIndex = 0;
  String? _feedError;
  ReviewVideoSurfaceController? _activeController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _controllerFactory =
        widget.controllerFactory ?? const DefaultReviewVideoControllerFactory();
    _loadInitialPage();
  }

  @override
  void dispose() {
    _disposeActiveController();
    _pageController.dispose();
    super.dispose();
  }

  void _disposeActiveController() {
    final controller = _activeController;
    _activeController = null;
    controller?.dispose();
  }

  Future<void> _loadInitialPage() async {
    setState(() {
      _isInitialLoading = true;
      _feedError = null;
    });

    try {
      final page = await widget.reviewsApiClient.fetchPlaceReviews(
        widget.placeId,
        offset: 0,
        limit: widget.pageSize,
      );
      if (!mounted) return;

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

      if (_items.isNotEmpty) {
        _activateControllerForIndex(0);
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _isInitialLoading = false;
        _feedError = err.toString();
      });
    }
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() {
      _isLoadingMore = true;
    });

    try {
      final page = await widget.reviewsApiClient.fetchPlaceReviews(
        widget.placeId,
        offset: _items.length,
        limit: widget.pageSize,
      );
      if (!mounted) return;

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
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingMore = false;
      });
    }
  }

  void _activateControllerForIndex(int index) {
    if (index < 0 || index >= _items.length) return;
    _disposeActiveController();

    final streamUrl = _items[index].videoStreamUrl?.trim();
    if (streamUrl == null || streamUrl.isEmpty) {
      setState(() {
        _activeIndex = index;
      });
      return;
    }

    final controller = _controllerFactory.create(streamUrl);
    setState(() {
      _activeIndex = index;
      _activeController = controller;
    });
    controller.initialize();
  }

  void _onPageChanged(int index) {
    _activateControllerForIndex(index);

    if (_hasMore &&
        !_isLoadingMore &&
        index >= _items.length - _prefetchThreshold) {
      _loadNextPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (_requiresNetwork) _buildNetworkBanner(context),
        Expanded(child: _buildBody(context)),
      ],
    );
  }

  Widget _buildNetworkBanner(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: theme.colorScheme.secondaryContainer,
      child: Row(
        children: [
          Icon(
            Icons.wifi,
            size: 16,
            color: theme.colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _networkDisclaimer,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isInitialLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Đang tải Video Review...'),
            ],
          ),
        ),
      );
    }

    if (_feedError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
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
                'Phạm vi offline chỉ hỗ trợ Itinerary đã lưu trên thiết bị; hãy kết nối mạng để tải video hoặc xem link nguồn trong Itinerary.',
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
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Chưa có Video Review cho ${widget.placeName}.',
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Stack(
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
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LinearProgressIndicator(),
          ),
      ],
    );
  }

  Widget _buildPage(BuildContext context, int index, ReviewFeedItem item) {
    final hasDirectStream =
        item.videoStreamUrl != null && item.videoStreamUrl!.trim().isNotEmpty;
    final isActive = index == _activeIndex && _activeController != null;
    final theme = Theme.of(context);
    final isVerified =
        item.verificationStatus == ReviewVerificationStatus.verified;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            color: Colors.black,
            child: !hasDirectStream
                ? _buildExternalVideoPreview(context, item)
                : isActive
                    ? _buildActiveVideoArea(context, _activeController!, item)
                    : const Center(
                        child: Icon(
                          Icons.play_circle_outline,
                          size: 56,
                          color: Colors.white54,
                        ),
                      ),
          ),
        ),
        Material(
          color: theme.colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Nguồn: ${item.attribution}',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isVerified
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(4),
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
                    const SizedBox(width: 8),
                    Text(
                      '${index + 1}/$_totalCount',
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
                if (item.cleanedSummary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(item.cleanedSummary, style: theme.textTheme.bodyMedium),
                ],
                if (item.highlightedFoods.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Món nổi bật: ${item.highlightedFoods.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (item.costTips.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Tip chi phí: ${item.costTips.join(' • ')}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 6),
                InkWell(
                  onTap: () => copySourceUrlWithFeedback(context, item.sourceUrl),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      item.sourceUrl,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExternalVideoPreview(
    BuildContext context,
    ReviewFeedItem item,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.ondemand_video_outlined,
              size: 52,
              color: Colors.white70,
            ),
            const SizedBox(height: 12),
            const Text(
              'Link video gốc (cần mạng để mở)',
              style: TextStyle(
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
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => copySourceUrlWithFeedback(context, item.sourceUrl),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54),
              ),
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Sao chép link video gốc'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveVideoArea(
    BuildContext context,
    ReviewVideoSurfaceController controller,
    ReviewFeedItem item,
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
            return controller.buildVideoSurface(context);
          case ReviewVideoPlaybackState.networkError:
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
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
}
