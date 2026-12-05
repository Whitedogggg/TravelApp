import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/external_url_launcher.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/review_video_controller.dart';

class _FakeExternalUrlLauncher implements ExternalUrlLauncher {
  _FakeExternalUrlLauncher({
    this.result = true,
  });

  bool result;
  Object? errorToThrow;
  final List<Uri> launchedUrls = [];

  @override
  Future<bool> launchExternalUrl(Uri url) async {
    launchedUrls.add(url);
    final err = errorToThrow;
    if (err != null) {
      throw err;
    }
    return result;
  }
}

class _FakeRailApiClient
    implements
        ItineraryApiClient,
        DestinationsApiClient,
        PlaceReviewsApiClient {
  _FakeRailApiClient({
    required this.destinationReviews,
    this.placeReviews = const {},
    this.destinations = const [
      DestinationSummary(
        destinationId: 'da-lat',
        name: 'Đà Lạt',
        province: 'Lâm Đồng',
        placeCount: 2,
        verifiedReviewCount: 1,
        unverifiedReviewCount: 1,
      ),
    ],
    this.placesByDestination = const {},
  });

  final Map<String, DestinationReviewsPage> destinationReviews;
  final Map<String, PlaceReviewsPage> placeReviews;
  final List<DestinationSummary> destinations;
  final Map<String, PlacesPage> placesByDestination;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    return Itinerary(
          destinationId: request.destinationId,
          destinationName: 'Đà Lạt',
          daysCount: request.days,
          budgetMode: request.budgetMode,
          preferences: request.preferences,
          currency: 'VND',
          totalEstCost: 30000,
          costBreakdown: const CostBreakdown(
            food: 30000,
            tickets: 0,
            movement: 0,
            lodging: 0,
          ),
          estCostIsEstimate: true,
          costLabel: 'Ước tính tham khảo',
          days: const [],
        );
  }

  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    return DestinationsPage(
      offset: offset,
      limit: limit,
      totalCount: destinations.length,
      hasMore: false,
      items: destinations,
    );
  }

  @override
  Future<PlacesPage> listDestinationPlaces(
    String destinationId, {
    int offset = 0,
    int limit = 20,
    PlaceType? placeType,
    BudgetTier? budgetTier,
  }) async {
    return placesByDestination[destinationId] ??
        PlacesPage(
          destinationId: destinationId,
          offset: offset,
          limit: limit,
          totalCount: 0,
          hasMore: false,
          items: const [],
        );
  }

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(
    String placeId, {
    int offset = 0,
    int limit = 5,
  }) async {
    return placeReviews[placeId] ??
        PlaceReviewsPage(
          placeId: placeId,
          totalCount: 0,
          hasMore: false,
          requiresNetwork: true,
          items: const [],
        );
  }

  @override
  Future<DestinationReviewsPage> fetchDestinationReviews(
    String destinationId, {
    int offset = 0,
    int limit = 5,
  }) async {
    return destinationReviews[destinationId] ??
        DestinationReviewsPage(
          destinationId: destinationId,
          totalCount: 0,
          hasMore: false,
          requiresNetwork: true,
          items: const [],
        );
  }
}

class _FakeVideoController extends ReviewVideoSurfaceController {
  _FakeVideoController(this.sourceUrl);

  @override
  final String sourceUrl;
  ReviewVideoPlaybackState _state = ReviewVideoPlaybackState.idle;
  bool _isPlaying = false;
  bool _isMuted = false;
  bool _isDisposed = false;

  @override
  ReviewVideoPlaybackState get state => _state;

  @override
  String? get errorMessage => null;

  @override
  bool get isPlaying => _isPlaying;

  @override
  bool get isMuted => _isMuted;

  @override
  double get progress => 0.4;

  @override
  bool get isDisposed => _isDisposed;

  @override
  Future<void> initialize() async {
    if (_isDisposed) return;
    _state = ReviewVideoPlaybackState.ready;
    _isPlaying = true;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    if (_isDisposed) return;
    _isPlaying = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) return;
    _isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> setMuted(bool muted) async {
    if (_isDisposed) return;
    _isMuted = muted;
    notifyListeners();
  }

  @override
  Widget buildVideoSurface(BuildContext context) {
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Text(
          'Stream: $sourceUrl',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

class _FakeVideoControllerFactory implements ReviewVideoControllerFactory {
  final List<_FakeVideoController> created = [];

  @override
  ReviewVideoSurfaceController create(String sourceUrl) {
    final controller = _FakeVideoController(sourceUrl);
    created.add(controller);
    return controller;
  }
}

void main() {
  test(
    'UrlLauncherExternalUrlLauncher returns false gracefully when url_launcher platform plugin is unavailable',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const launcher = UrlLauncherExternalUrlLauncher();
      final launched = await launcher.launchExternalUrl(
        Uri.parse('https://www.tiktok.com/@dalatangi/video/731001'),
      );
      expect(launched, isFalse);
    },
  );

  testWidgets(
    'Video rail Mở video gốc launches source_url via ExternalUrlLauncher and falls back to clipboard on failure or MissingPluginException',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? lastClipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          lastClipboardText =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final launcher = _FakeExternalUrlLauncher(result: true);
      final apiClient = _FakeRailApiClient(
        destinationReviews: const {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 1,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-banh-mi-xiu-mai-bh',
                placeName: 'Bánh Mì Xíu Mại Bé Linh',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                estCost: 30000,
                lat: 11.9389,
                lng: 108.4352,
                reviewId: 'rev-open-1',
                sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
                attribution: '@dalatangi (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Xíu mại nóng hổi ăn kèm bánh mì giòn.',
                highlightedFoods: ['Xíu mại chén'],
                costTips: ['30.000 VND'],
              ),
            ],
          ),
        },
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: InMemoryFavoritePlacesStore(),
            videoControllerFactory: _FakeVideoControllerFactory(),
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      final openSourceFinder =
          find.byKey(const Key('video-open-source-button-0'));
      expect(openSourceFinder, findsOneWidget);
      final openRect = tester.getRect(openSourceFinder);
      expect(openRect.width, greaterThanOrEqualTo(44));
      expect(openRect.height, greaterThanOrEqualTo(48));

      // 1. Successful external launch.
      await tester.tap(openSourceFinder);
      await tester.pumpAndSettle();
      expect(
        launcher.launchedUrls,
        [Uri.parse('https://www.tiktok.com/@dalatangi/video/731001')],
      );

      // 2. Launcher returns false -> graceful clipboard fallback with user notice.
      launcher.result = false;
      await tester.tap(openSourceFinder);
      await tester.pumpAndSettle();
      expect(
        lastClipboardText,
        'https://www.tiktok.com/@dalatangi/video/731001',
      );
      expect(
        find.textContaining('Không thể mở link ngoài — đã sao chép link nguồn'),
        findsOneWidget,
      );

      // Dismiss fallback SnackBar before testing MissingPluginException path.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 3. Launcher throws MissingPluginException -> graceful clipboard fallback.
      lastClipboardText = null;
      launcher.errorToThrow = MissingPluginException('No url_launcher');
      await tester.tap(openSourceFinder);
      await tester.pumpAndSettle();
      expect(
        lastClipboardText,
        'https://www.tiktok.com/@dalatangi/video/731001',
      );
      expect(
        find.textContaining('Không thể mở link ngoài — đã sao chép link nguồn'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Double-tap triggers heart burst + haptic and saves Place to FavoritePlacesStore & Đã lưu, while rail Lưu Place toggles cleanly',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final hapticCalls = <dynamic>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add(call.arguments);
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final favoriteStore = InMemoryFavoritePlacesStore();
      final factory = _FakeVideoControllerFactory();
      final apiClient = _FakeRailApiClient(
        destinationReviews: const {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 2,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-banh-mi-xiu-mai-bh',
                placeName: 'Bánh Mì Xíu Mại Bé Linh',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                estCost: 30000,
                lat: 11.9389,
                lng: 108.4352,
                reviewId: 'rev-stream-fav',
                sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
                videoStreamUrl: 'https://cdn.example.com/streams/731001.mp4',
                attribution: '@dalatangi (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Xíu mại nóng hổi ăn kèm bánh mì giòn.',
                highlightedFoods: ['Xíu mại chén'],
                costTips: ['30.000 VND'],
              ),
              ReviewFeedItem(
                placeId: 'dl-an-cafe',
                placeName: 'An Cafe',
                placeType: PlaceType.cafe,
                budgetTier: BudgetTier.moderate,
                estCost: 55000,
                lat: 11.9410,
                lng: 108.4380,
                reviewId: 'rev-story-fav',
                sourceUrl: 'https://www.youtube.com/watch?v=ancafe2',
                attribution: 'Mê Cà Phê (YouTube)',
                verificationStatus: ReviewVerificationStatus.verified,
                cleanedSummary: 'Quán gỗ yên bình giữa thông.',
                highlightedFoods: ['Cà phê phin'],
                costTips: ['55.000 VND'],
              ),
            ],
          ),
        },
      );

      // Pump with animations enabled first to test animated heart burst.
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: favoriteStore,
            videoControllerFactory: factory,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      final favButton0 = find.byKey(const Key('video-favorite-button-0'));
      expect(favButton0, findsOneWidget);
      final favRect = tester.getRect(favButton0);
      expect(favRect.width, greaterThanOrEqualTo(44));
      expect(favRect.height, greaterThanOrEqualTo(48));

      // Single tap still toggles play/pause on direct stream video (wait past kDoubleTapTimeout).
      await tester.tap(find.byKey(const Key('video-stage-tap-target')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(factory.created.single.isPlaying, isFalse);
      await tester.tap(find.byKey(const Key('video-stage-tap-target')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(factory.created.single.isPlaying, isTrue);

      // Double-tap center of Video card -> triggers heart burst + haptic + saves Place.
      final gestureSurface0 =
          find.byKey(const Key('video-card-gesture-surface-0'));
      await tester.tap(gestureSurface0);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(gestureSurface0);
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.byKey(const Key('video-heart-burst')), findsOneWidget);
      expect(hapticCalls, contains('HapticFeedbackType.lightImpact'));

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('video-heart-burst')), findsNothing);
      expect(
        await favoriteStore.isFavorite('dl-banh-mi-xiu-mai-bh'),
        isTrue,
      );
      expect(find.text('(1)'), findsOneWidget);

      // Second double-tap keeps Place saved (idempotent save, does not remove).
      await tester.tap(gestureSurface0);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(gestureSurface0);
      await tester.pumpAndSettle();
      expect(
        await favoriteStore.isFavorite('dl-banh-mi-xiu-mai-bh'),
        isTrue,
      );
      expect(find.text('(1)'), findsOneWidget);

      // Verify immediately reflected in Đã lưu tab.
      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
      expect(find.textContaining('11.9389, 108.4352'), findsNothing);

      // Return to Video, toggle off via rail button -> badge clears and Đã lưu empties.
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      await tester.tap(favButton0);
      await tester.pumpAndSettle();

      expect(
        await favoriteStore.isFavorite('dl-banh-mi-xiu-mai-bh'),
        isFalse,
      );
      expect(find.text('(1)'), findsNothing);

      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();
      expect(
        find.text('Chưa có địa điểm yêu thích nào được lưu offline.'),
        findsOneWidget,
      );

      // Switch back to Video, swipe to Rich Story Card (index 1), and test double-tap under reduced-motion.
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(0, -500));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: favoriteStore,
            videoControllerFactory: factory,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(0, -500));
      await tester.pumpAndSettle();

      final gestureSurface1 =
          find.byKey(const Key('video-card-gesture-surface-1'));
      await tester.tap(gestureSurface1);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(gestureSurface1);
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('video-heart-burst')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('video-heart-burst')), findsNothing);
      expect(await favoriteStore.isFavorite('dl-an-cafe'), isTrue);
    },
  );

  testWidgets(
    'Tapping Xem trên Bản đồ on Video rail jumps to Bản đồ focused on that Place DB coordinates and details',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final factory = _FakeVideoControllerFactory();
      final apiClient = _FakeRailApiClient(
        destinationReviews: const {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 1,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-banh-mi-xiu-mai-bh',
                placeName: 'Bánh Mì Xíu Mại Bé Linh',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                estCost: 30000,
                lat: 11.9389,
                lng: 108.4352,
                reviewId: 'rev-map-jump-1',
                sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
                videoStreamUrl: 'https://cdn.example.com/streams/731001.mp4',
                attribution: '@dalatangi (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Xíu mại nóng hổi ăn kèm bánh mì giòn.',
                highlightedFoods: ['Xíu mại chén'],
                costTips: ['30.000 VND'],
              ),
            ],
          ),
        },
        placesByDestination: const {
          'da-lat': PlacesPage(
            destinationId: 'da-lat',
            offset: 0,
            limit: 50,
            totalCount: 1,
            hasMore: false,
            items: [
              PlaceSummary(
                placeId: 'dl-banh-mi-xiu-mai-bh',
                name: 'Bánh Mì Xíu Mại Bé Linh',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                estCost: 30000,
                priceMin: 25000,
                priceMax: 40000,
                avgDurationMins: 35,
                lat: 11.9389,
                lng: 108.4352,
                verifiedReviewCount: 0,
                unverifiedReviewCount: 1,
                verificationStatus: ReviewVerificationStatus.unverified,
              ),
            ],
          ),
        },
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: InMemoryFavoritePlacesStore(),
            videoControllerFactory: factory,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      // Verify all 4 required rail actions meet >= 44pt width and >= 48dp height.
      for (final key in const [
        Key('video-favorite-button-0'),
        Key('video-map-jump-button-0'),
        Key('video-detail-sheet-button-0'),
        Key('video-open-source-button-0'),
      ]) {
        expect(find.byKey(key), findsOneWidget);
        final rect = tester.getRect(find.byKey(key));
        expect(rect.width, greaterThanOrEqualTo(44));
        expect(rect.height, greaterThanOrEqualTo(48));
      }

      expect(factory.created.single.isDisposed, isFalse);

      // Jump from Video -> Bản đồ.
      await tester.tap(find.byKey(const Key('video-map-jump-button-0')));
      await tester.pumpAndSettle();

      expect(factory.created.single.isDisposed, isTrue);
      expect(find.text('Bản đồ • Đà Lạt'), findsOneWidget);
      expect(
        find.byKey(const Key('destination-place-inspector')),
        findsOneWidget,
      );
      expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
      expect(find.textContaining('35 phút'), findsOneWidget);
      expect(
        find.textContaining('Review: 0 đã kiểm chứng / 1 chưa kiểm chứng'),
        findsOneWidget,
      );
      expect(find.textContaining('11.9389, 108.4352'), findsNothing);
      expect(find.text('Chưa kiểm chứng'), findsWidgets);
    },
  );

  testWidgets(
    'End-to-end Khám phá -> Video -> Lưu Place -> Bản đồ -> Đã lưu works across Night Obsidian Dark & Aurora Mist Light without auth sync',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final launcher = _FakeExternalUrlLauncher(result: true);
      final favoriteStore = InMemoryFavoritePlacesStore();
      final apiClient = _FakeRailApiClient(
        destinations: const [
          DestinationSummary(
            destinationId: 'da-lat',
            name: 'Đà Lạt',
            province: 'Lâm Đồng',
            placeCount: 1,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 1,
          ),
          DestinationSummary(
            destinationId: 'ha-noi',
            name: 'Hà Nội',
            province: 'Hà Nội',
            placeCount: 1,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 2,
          ),
        ],
        placesByDestination: const {
          'ha-noi': PlacesPage(
            destinationId: 'ha-noi',
            offset: 0,
            limit: 20,
            totalCount: 1,
            hasMore: false,
            items: [
              PlaceSummary(
                placeId: 'hn-pho-bat-dan',
                name: 'Phở Gia Truyền Bát Đàn',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                estCost: 55000,
                priceMin: 45000,
                priceMax: 65000,
                avgDurationMins: 40,
                lat: 21.0333,
                lng: 105.8453,
                verifiedReviewCount: 0,
                unverifiedReviewCount: 2,
                verificationStatus: ReviewVerificationStatus.unverified,
              ),
            ],
          ),
        },
        placeReviews: const {
          'hn-pho-bat-dan': PlaceReviewsPage(
            placeId: 'hn-pho-bat-dan',
            totalCount: 1,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                reviewId: 'rev-hn-pho-1',
                sourceUrl: 'https://www.tiktok.com/@hanoifood/video/888',
                attribution: '@hanoifood (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Nước dùng thanh ngọt, thịt bò tái mềm.',
                highlightedFoods: ['Phở tái nạm'],
                costTips: ['55.000 VND/tô'],
                experienceNotes: ['Nên đi sớm trước 8h.'],
              ),
            ],
          ),
        },
        destinationReviews: const {},
      );

      // Launch in Night Obsidian Dark Mode.
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            platformBrightness: Brightness.dark,
            disableAnimations: true,
          ),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: favoriteStore,
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Khám phá -> select Hà Nội -> open single-Place Video.
      await tester.tap(find.text('Khám phá'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('explore-destination-ha-noi')),
      );
      await tester.tap(find.byKey(const Key('explore-destination-ha-noi')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('explore-place-video-hn-pho-bat-dan')),
      );
      await tester.tap(
        find.byKey(const Key('explore-place-video-hn-pho-bat-dan')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Video Review • Phở Gia Truyền Bát Đàn'), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byKey(const Key('video-favorite-button-0'))))
            .brightness,
        Brightness.dark,
      );

      // 2. Save Place via rail button & open Review detail glass sheet.
      await tester.tap(find.byKey(const Key('video-favorite-button-0')));
      await tester.pumpAndSettle();
      expect(find.text('(1)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('video-detail-sheet-button-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('review-detail-glass-sheet')), findsOneWidget);
      expect(find.text('Nên đi sớm trước 8h.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('review-detail-open-source')));
      await tester.pumpAndSettle();
      expect(
        launcher.launchedUrls,
        [Uri.parse('https://www.tiktok.com/@hanoifood/video/888')],
      );

      // Close sheet before jumping to Bản đồ.
      Navigator.of(
        tester.element(find.byKey(const Key('review-detail-glass-sheet'))),
      ).pop();
      await tester.pumpAndSettle();

      // 3. Jump from single-Place Video -> Bản đồ focused on Phở Gia Truyền Bát Đàn.
      await tester.tap(find.byKey(const Key('video-map-jump-button-0')));
      await tester.pumpAndSettle();

      expect(find.text('Bản đồ • Hà Nội'), findsOneWidget);
      expect(
        find.byKey(const Key('destination-place-inspector')),
        findsOneWidget,
      );
      expect(find.text('Phở Gia Truyền Bát Đàn'), findsOneWidget);
      expect(find.textContaining('21.0333, 105.8453'), findsNothing);

      // 4. Switch to Đã lưu -> verify local favorite Place + offline boundary + zero sync/auth UI.
      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Phở Gia Truyền Bát Đàn'), findsOneWidget);
      expect(find.textContaining('21.0333, 105.8453'), findsNothing);
      expect(
        find.textContaining('không đồng bộ máy chủ trong MVP'),
        findsOneWidget,
      );
      expect(find.textContaining('Đăng nhập'), findsNothing);
      expect(find.textContaining('Đồng bộ'), findsNothing);

      // 5. Switch brightness to Aurora Mist Light Mode and verify adaptive theme updates cleanly.
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            platformBrightness: Brightness.light,
            disableAnimations: true,
          ),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: favoriteStore,
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Trang chủ'))).brightness,
        Brightness.light,
      );
    },
  );

  testWidgets(
    'Double-tapping a playing video triggers heart burst + saves favorite WITHOUT pausing playback, and tapping Rich Story Card buttons twice does NOT trigger heart burst',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final launcher = _FakeExternalUrlLauncher(result: true);
      final favoriteStore = InMemoryFavoritePlacesStore();
      final factory = _FakeVideoControllerFactory();
      final apiClient = _FakeRailApiClient(
        destinationReviews: const {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 2,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-banh-mi-xiu-mai-bh',
                placeName: 'Bánh Mì Xíu Mại Bé Linh',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                estCost: 30000,
                lat: 11.9389,
                lng: 108.4352,
                reviewId: 'rev-playing-1',
                sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
                videoStreamUrl: 'https://cdn.example.com/streams/731001.mp4',
                attribution: '@dalatangi (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Xíu mại nóng hổi ăn kèm bánh mì giòn.',
                highlightedFoods: ['Xíu mại chén'],
                costTips: ['30.000 VND'],
              ),
              ReviewFeedItem(
                placeId: 'dl-an-cafe',
                placeName: 'An Cafe',
                placeType: PlaceType.cafe,
                budgetTier: BudgetTier.moderate,
                estCost: 55000,
                lat: 11.9410,
                lng: 108.4380,
                reviewId: 'rev-story-buttons-2',
                sourceUrl: 'https://www.youtube.com/watch?v=ancafe2',
                attribution: 'Mê Cà Phê (YouTube)',
                verificationStatus: ReviewVerificationStatus.verified,
                cleanedSummary: 'Quán gỗ yên bình giữa thông.',
                highlightedFoods: ['Cà phê phin'],
                costTips: ['55.000 VND'],
              ),
            ],
          ),
        },
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: favoriteStore,
            videoControllerFactory: factory,
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      final controller = factory.created.single;
      expect(controller.isPlaying, isTrue);

      // Double-tap playing video stage -> heart burst + saved favorite, playback stays playing.
      final stageTarget = find.byKey(const Key('video-stage-tap-target'));
      await tester.tap(stageTarget);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(stageTarget);
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.byKey(const Key('video-heart-burst')), findsOneWidget);
      expect(controller.isPlaying, isTrue);

      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(controller.isPlaying, isTrue);
      expect(
        await favoriteStore.isFavorite('dl-banh-mi-xiu-mai-bh'),
        isTrue,
      );

      // Swipe to Rich Story Card (index 1).
      await tester.drag(find.byType(PageView), const Offset(0, -500));
      await tester.pumpAndSettle();

      // Tap 'Mở video gốc' twice quickly -> opens URL, NEVER triggers heart burst or favorite.
      final openBtn = find.byKey(const Key('video-rich-card-open-source'));
      expect(openBtn, findsOneWidget);
      await tester.tap(openBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(openBtn);
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.byKey(const Key('video-heart-burst')), findsNothing);
      expect(await favoriteStore.isFavorite('dl-an-cafe'), isFalse);
      expect(launcher.launchedUrls, hasLength(2));

      // Tap 'Sao chép link video gốc' twice quickly -> copies link, NEVER triggers heart burst.
      final copyBtn = find.byKey(const Key('video-rich-card-copy-source'));
      expect(copyBtn, findsOneWidget);
      await tester.tap(copyBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(copyBtn);
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.byKey(const Key('video-heart-burst')), findsNothing);
      expect(await favoriteStore.isFavorite('dl-an-cafe'), isFalse);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Sample Review shows Dữ liệu mẫu without external-link actions while a real Review keeps them',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sampleUrl = 'https://example.com/du-lieu-mau/rev-dl-bm-1';
      final apiClient = _FakeRailApiClient(
        destinationReviews: const {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 2,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-banh-mi-xiu-mai-bh',
                placeName: 'Bánh Mì Xíu Mại Bé Linh',
                lat: 11.9389,
                lng: 108.4352,
                reviewId: 'rev-dl-bm-1',
                sourceUrl: sampleUrl,
                attribution: '@du_lieu_mau (Dữ liệu mẫu)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Xíu mại nóng hổi.',
                highlightedFoods: [],
                costTips: [],
                isSample: true,
              ),
              ReviewFeedItem(
                placeId: 'dl-an-cafe',
                placeName: 'An Cafe',
                lat: 11.94,
                lng: 108.43,
                reviewId: 'rev-real-1',
                sourceUrl: 'https://www.tiktok.com/@real/video/1',
                attribution: '@real (TikTok)',
                verificationStatus: ReviewVerificationStatus.verified,
                cleanedSummary: 'Cà phê view đồi.',
                highlightedFoods: [],
                costTips: [],
              ),
            ],
          ),
        },
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: InMemoryFavoritePlacesStore(),
            videoControllerFactory: _FakeVideoControllerFactory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      expect(find.text('Dữ liệu mẫu'), findsWidgets);
      expect(find.byKey(const Key('video-open-source-button-0')), findsNothing);
      expect(
        find.byKey(const Key('video-rich-card-open-source')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('video-rich-card-copy-source')),
        findsNothing,
      );
      expect(find.text(sampleUrl), findsNothing);

      await tester.tap(find.byKey(const Key('video-detail-sheet-button-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('review-detail-open-source')), findsNothing);
      expect(find.byKey(const Key('review-detail-copy-source')), findsNothing);
      expect(find.text(sampleUrl), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(PageView), const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(find.text('Dữ liệu mẫu'), findsNothing);
      expect(
        find.byKey(const Key('video-open-source-button-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('video-rich-card-open-source')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Curated TikTok Review shows thumbnail, creator caption and a separate Ghi chú của TravelApp next to the original link',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sourceUrl =
          'https://www.tiktok.com/@an_vat_cao_nguyen/video/7301234567890123456';
      const caption = 'Bánh căn nóng giòn ở chợ đêm #dalat';
      const note = 'Bánh căn trứng cút khoảng 40.000 VND, đi trước 19h.';
      final item = ReviewFeedItem.fromJson({
        'place_id': 'dl-banh-can',
        'place_name': 'Quán Bánh Căn',
        'lat': 11.94,
        'lng': 108.43,
        'review_id': 'rev-tt-1',
        'source_url': sourceUrl,
        'attribution': '@an_vat_cao_nguyen (TikTok)',
        'verification_status': 'unverified',
        'cleaned_summary': '',
        'highlighted_foods': <String>[],
        'cost_tips': <String>[],
        'experience_notes': <String>[],
        'is_sample': false,
        'embed_id': '7301234567890123456',
        'thumbnail_url': 'https://p16-sign.tiktokcdn.com/thumb.jpeg',
        'caption': caption,
        'curator_note': note,
      });
      final apiClient = _FakeRailApiClient(
        destinationReviews: {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 1,
            hasMore: false,
            requiresNetwork: true,
            items: [item],
          ),
        },
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: InMemoryFavoritePlacesStore(),
            videoControllerFactory: _FakeVideoControllerFactory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('video-thumbnail-0')), findsOneWidget);
      expect(find.text(caption), findsOneWidget);
      final noteBlock = find.byKey(const Key('video-curator-note-0'));
      expect(noteBlock, findsOneWidget);
      expect(
        find.descendant(
          of: noteBlock,
          matching: find.text('Ghi chú của TravelApp'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: noteBlock, matching: find.text(note)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: noteBlock, matching: find.text(sourceUrl)),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('video-detail-sheet-button-0')));
      await tester.pumpAndSettle();
      final sheetNote = find.byKey(const Key('review-detail-curator-note'));
      expect(
        find.descendant(of: sheetNote, matching: find.text(note)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetNote, matching: find.text(sourceUrl)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('review-detail-glass-sheet')),
          matching: find.text(caption),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'A TikTok Review without thumbnail or caption shows an intentional poster, not a blank card',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      ReviewFeedItem tiktok(String id) => ReviewFeedItem.fromJson({
            'place_id': 'dl-banh-can',
            'place_name': 'Quán Bánh Căn',
            'lat': 11.94,
            'lng': 108.43,
            'review_id': 'rev-$id',
            'source_url': 'https://www.tiktok.com/@an_vat_cao_nguyen/video/$id',
            'attribution': '@an_vat_cao_nguyen (TikTok)',
            'verification_status': 'unverified',
            'cleaned_summary': '',
            'highlighted_foods': <String>[],
            'cost_tips': <String>[],
            'experience_notes': <String>[],
            'is_sample': false,
            'embed_id': id,
          });
      final apiClient = _FakeRailApiClient(
        destinationReviews: {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 2,
            hasMore: false,
            requiresNetwork: true,
            items: [tiktok('7301234567890123456'), tiktok('7301234567890123457')],
          ),
        },
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: InMemoryFavoritePlacesStore(),
            videoControllerFactory: _FakeVideoControllerFactory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('video-thumbnail-0')), findsNothing);
      final poster = find.byKey(const Key('video-poster-0'));
      expect(poster, findsOneWidget);
      expect(
        find.descendant(of: poster, matching: find.text('Video TikTok')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'A Place opened from Video without a DB summary shows no duration, price or review counts',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final apiClient = _FakeRailApiClient(
        destinationReviews: const {
          'da-lat': DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 1,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-not-in-db-page',
                placeName: 'Quán Chưa Tải',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                estCost: 30000,
                lat: 11.9389,
                lng: 108.4352,
                reviewId: 'rev-no-summary',
                sourceUrl: 'https://www.tiktok.com/@real/video/2',
                attribution: '@real (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Ngon.',
                highlightedFoods: [],
                costTips: [],
              ),
            ],
          ),
        },
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
            favoritePlacesStore: InMemoryFavoritePlacesStore(),
            videoControllerFactory: _FakeVideoControllerFactory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('video-map-jump-button-0')));
      await tester.pumpAndSettle();

      final inspector = find.byKey(const Key('destination-place-inspector'));
      expect(inspector, findsOneWidget);
      expect(
        find.descendant(of: inspector, matching: find.text('Quán Chưa Tải')),
        findsOneWidget,
      );
      for (final placeholder in ['phút', 'VND', 'Miễn phí', 'Review:']) {
        expect(
          find.descendant(
            of: inspector,
            matching: find.textContaining(placeholder),
          ),
          findsNothing,
          reason: 'unknown field must be omitted: $placeholder',
        );
      }
    },
  );
}
