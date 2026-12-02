import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/screens/saved_itineraries_screen.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/liquid_glass_bottom_bar.dart';
import 'package:travelapp/widgets/place_summary_widgets.dart';
import 'package:travelapp/widgets/review_video_feed.dart';

class _StubItineraryApiClient implements ItineraryApiClient {
  const _StubItineraryApiClient(this.itinerary);

  final Itinerary itinerary;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    return itinerary;
  }
}

class FakePlaceReviewsApiClient implements PlaceReviewsApiClient {
  FakePlaceReviewsApiClient({
    required this.pagesByOffset,
    this.destinationPagesByOffset = const {},
    this.error,
  });

  final Map<int, PlaceReviewsPage> pagesByOffset;
  final Map<String, Map<int, DestinationReviewsPage>> destinationPagesByOffset;
  Object? error;
  final List<(int offset, int limit)> requests = [];
  final List<(String destinationId, int offset, int limit)> destinationRequests =
      [];

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(
    String placeId, {
    int offset = 0,
    int limit = 5,
  }) async {
    requests.add((offset, limit));
    if (error != null) {
      throw error!;
    }
    return pagesByOffset[offset] ??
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
    destinationRequests.add((destinationId, offset, limit));
    if (error != null) {
      throw error!;
    }
    return destinationPagesByOffset[destinationId]?[offset] ??
        DestinationReviewsPage(
          destinationId: destinationId,
          totalCount: 0,
          hasMore: false,
          requiresNetwork: true,
          items: const [],
        );
  }
}

class FakeReviewVideoController extends ReviewVideoSurfaceController {
  FakeReviewVideoController(this.sourceUrl, {this.shouldFail = false});

  @override
  final String sourceUrl;
  final bool shouldFail;

  ReviewVideoPlaybackState _state = ReviewVideoPlaybackState.idle;
  String? _errorMessage;
  bool _isPlaying = false;
  bool _isMuted = false;
  final double _progress = 0.25;
  bool _isDisposed = false;
  int initializeCalls = 0;
  int disposeCalls = 0;

  @override
  ReviewVideoPlaybackState get state => _state;

  @override
  String? get errorMessage => _errorMessage;

  @override
  bool get isPlaying => _isPlaying;

  @override
  bool get isMuted => _isMuted;

  @override
  double get progress => _progress;

  @override
  bool get isDisposed => _isDisposed;

  @override
  Future<void> initialize() async {
    if (_isDisposed) return;
    initializeCalls += 1;
    if (shouldFail) {
      _state = ReviewVideoPlaybackState.networkError;
      _errorMessage = 'Offline stream unavailable';
      _isPlaying = false;
      notifyListeners();
      return;
    }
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
          'Video stream: $sourceUrl',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    disposeCalls += 1;
    super.dispose();
  }
}

class FakeReviewVideoControllerFactory implements ReviewVideoControllerFactory {
  FakeReviewVideoControllerFactory({this.failingUrls = const {}});

  final Set<String> failingUrls;
  final List<FakeReviewVideoController> createdControllers = [];

  @override
  ReviewVideoSurfaceController create(String sourceUrl) {
    final controller = FakeReviewVideoController(
      sourceUrl,
      shouldFail: failingUrls.contains(sourceUrl),
    );
    createdControllers.add(controller);
    return controller;
  }
}

void main() {
  test(
      'HttpItineraryApiClient implements PlaceReviewsApiClient and parses PlaceReviewsPage',
      () async {
    final mockHttp = MockClient((request) async {
      expect(request.method, 'GET');
      expect(
        request.url.toString(),
        'http://127.0.0.1:3000/api/places/dl-banh-mi-xiu-mai-bh/reviews?offset=0&limit=5',
      );

      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'place_id': 'dl-banh-mi-xiu-mai-bh',
            'total_count': 2,
            'has_more': false,
            'requires_network': true,
            'items': [
              {
                'review_id': 'rev-dl-bm-1',
                'source_url': 'https://www.tiktok.com/@dalatangi/video/731001',
                'video_stream_url': 'https://cdn.example.com/streams/731001.mp4',
                'attribution': '@dalatangi (TikTok)',
                'verification_status': 'verified',
                'cleaned_summary': 'Chén xíu mại nóng hổi ăn kèm bánh mì giòn.',
                'highlighted_foods': ['Bánh mì xíu mại chén'],
                'cost_tips': ['25.000–35.000 VND/phần'],
              },
            ],
          }),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });

    final PlaceReviewsApiClient client = HttpItineraryApiClient(
      baseUrl: 'http://127.0.0.1:3000',
      httpClient: mockHttp,
    );

    final page = await client.fetchPlaceReviews(
      'dl-banh-mi-xiu-mai-bh',
      offset: 0,
      limit: 5,
    );

    expect(page.placeId, 'dl-banh-mi-xiu-mai-bh');
    expect(page.totalCount, 2);
    expect(page.hasMore, false);
    expect(page.requiresNetwork, true);
    expect(page.items, hasLength(1));
    expect(page.items.single.reviewId, 'rev-dl-bm-1');
    expect(
      page.items.single.sourceUrl,
      'https://www.tiktok.com/@dalatangi/video/731001',
    );
    expect(
      page.items.single.videoStreamUrl,
      'https://cdn.example.com/streams/731001.mp4',
    );
    expect(page.items.single.attribution, '@dalatangi (TikTok)');
    expect(
      page.items.single.verificationStatus,
      ReviewVerificationStatus.verified,
    );
    expect(
      page.items.single.cleanedSummary,
      'Chén xíu mại nóng hổi ăn kèm bánh mì giòn.',
    );
    expect(page.items.single.highlightedFoods, ['Bánh mì xíu mại chén']);
    expect(page.items.single.costTips, ['25.000–35.000 VND/phần']);

    final failingClient = HttpItineraryApiClient(
      baseUrl: 'http://127.0.0.1:3000',
      httpClient: MockClient((_) async {
        return http.Response(
          jsonEncode({'error': 'not_found', 'message': 'Place not found'}),
          404,
        );
      }),
    );

    await expectLater(
      failingClient.fetchPlaceReviews('missing-place'),
      throwsA(
        isA<ApiClientException>().having(
          (e) => e.message,
          'message',
          'Place not found',
        ),
      ),
    );
  });

  test(
      'HttpItineraryApiClient.fetchDestinationReviews parses DestinationReviewsPage with Place metadata and 404 errors',
      () async {
    final mockHttp = MockClient((request) async {
      expect(request.method, 'GET');
      expect(
        request.url.toString(),
        'http://127.0.0.1:3000/api/destinations/da-lat/reviews?offset=0&limit=5',
      );

      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'destination_id': 'da-lat',
            'total_count': 2,
            'has_more': true,
            'requires_network': true,
            'items': [
              {
                'place_id': 'dl-banh-mi-xiu-mai-bh',
                'place_name': 'Bánh Mì Xíu Mại Bé Linh',
                'place_type': 'eating',
                'budget_tier': 'saving',
                'est_cost': 30000,
                'lat': 11.9389,
                'lng': 108.4352,
                'review_id': 'rev-dl-bm-1',
                'source_url': 'https://www.tiktok.com/@dalatangi/video/731001',
                'attribution': '@dalatangi (TikTok)',
                'verification_status': 'unverified',
                'cleaned_summary': 'Chén xíu mại nóng hổi ăn kèm bánh mì giòn.',
                'highlighted_foods': ['Bánh mì xíu mại chén'],
                'cost_tips': ['25.000–35.000 VND/phần'],
                'experience_notes': ['Quán bình dân lên món nhanh.'],
              },
            ],
          }),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });

    final PlaceReviewsApiClient client = HttpItineraryApiClient(
      baseUrl: 'http://127.0.0.1:3000',
      httpClient: mockHttp,
    );

    final page = await client.fetchDestinationReviews(
      'da-lat',
      offset: 0,
      limit: 5,
    );

    expect(page.destinationId, 'da-lat');
    expect(page.totalCount, 2);
    expect(page.hasMore, true);
    expect(page.requiresNetwork, true);
    expect(page.items, hasLength(1));

    final item = page.items.single;
    expect(item.placeId, 'dl-banh-mi-xiu-mai-bh');
    expect(item.placeName, 'Bánh Mì Xíu Mại Bé Linh');
    expect(item.placeType, PlaceType.eating);
    expect(item.budgetTier, BudgetTier.saving);
    expect(item.estCost, 30000);
    expect(item.lat, closeTo(11.9389, 1e-4));
    expect(item.lng, closeTo(108.4352, 1e-4));
    expect(item.experienceNotes, ['Quán bình dân lên món nhanh.']);
    expect(item.verificationStatus, ReviewVerificationStatus.unverified);

    final failingClient = HttpItineraryApiClient(
      baseUrl: 'http://127.0.0.1:3000',
      httpClient: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'error': 'not_found',
            'message': 'Destination not found',
          }),
          404,
        );
      }),
    );

    await expectLater(
      failingClient.fetchDestinationReviews('unknown-dest'),
      throwsA(
        isA<ApiClientException>().having(
          (e) => e.message,
          'message',
          'Destination not found',
        ),
      ),
    );
  });

  testWidgets(
      'ReviewVideoFeed renders vertical PageView, initializes only active video controller, disposes previous on swipe, and shows source attribution + network disclaimer',
      (WidgetTester tester) async {
    final fakeApi = FakePlaceReviewsApiClient(
      pagesByOffset: {
        0: const PlaceReviewsPage(
          placeId: 'dl-banh-mi-xiu-mai-bh',
          totalCount: 3,
          hasMore: false,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-1',
              sourceUrl: 'https://www.tiktok.com/@a/video/1',
              videoStreamUrl: 'https://cdn.example.com/streams/1.mp4',
              attribution: '@a (TikTok)',
              verificationStatus: ReviewVerificationStatus.verified,
              cleanedSummary: 'Bánh mì nóng giòn buổi sáng.',
              highlightedFoods: ['Xíu mại chén'],
              costTips: ['25.000 VND'],
            ),
            ReviewFeedItem(
              reviewId: 'rev-2',
              sourceUrl: 'https://www.youtube.com/watch?v=2',
              videoStreamUrl: 'https://cdn.example.com/streams/2.mp4',
              attribution: 'Kênh B (YouTube)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Sữa đậu nành ấm rất hợp trời lạnh.',
              highlightedFoods: [],
              costTips: [],
            ),
            ReviewFeedItem(
              reviewId: 'rev-3',
              sourceUrl: 'https://www.tiktok.com/@c/video/3',
              videoStreamUrl: 'https://cdn.example.com/streams/3.mp4',
              attribution: '@c (TikTok)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Nên đi trước 8h sáng.',
              highlightedFoods: [],
              costTips: [],
            ),
          ],
        ),
      },
    );
    final factory = FakeReviewVideoControllerFactory();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewVideoFeed(
            placeId: 'dl-banh-mi-xiu-mai-bh',
            placeName: 'Bánh Mì Xíu Mại Bé Linh',
            reviewsApiClient: fakeApi,
            controllerFactory: factory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Video Review cần kết nối mạng — không đảm bảo xem offline'),
      findsOneWidget,
    );
    expect(find.byType(PageView), findsOneWidget);
    expect(find.textContaining('@a (TikTok)'), findsOneWidget);
    expect(
      find.text('https://www.tiktok.com/@a/video/1'),
      findsOneWidget,
    );
    expect(find.text('Đã kiểm chứng'), findsOneWidget);
    expect(find.text('Bánh mì nóng giòn buổi sáng.'), findsOneWidget);
    expect(find.textContaining('Xíu mại chén'), findsOneWidget);

    // Only index 0 controller created & active; indices 1 and 2 are NOT created.
    expect(factory.createdControllers, hasLength(1));
    expect(
      factory.createdControllers[0].sourceUrl,
      'https://cdn.example.com/streams/1.mp4',
    );
    expect(factory.createdControllers[0].initializeCalls, 1);
    expect(factory.createdControllers[0].isDisposed, false);

    // Swipe vertically to page 1.
    await tester.drag(find.byType(PageView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.textContaining('Kênh B (YouTube)'), findsOneWidget);
    expect(find.text('Chưa kiểm chứng'), findsOneWidget);
    expect(factory.createdControllers, hasLength(2));
    expect(factory.createdControllers[0].isDisposed, true);
    expect(factory.createdControllers[0].disposeCalls, 1);
    expect(
      factory.createdControllers[1].sourceUrl,
      'https://cdn.example.com/streams/2.mp4',
    );
    expect(factory.createdControllers[1].isDisposed, false);
    expect(
      factory.createdControllers.where((c) => !c.isDisposed),
      hasLength(1),
    );
  });

  testWidgets(
      'ReviewVideoFeed lazy-loads next page when swiping near end without fetching all pages upfront',
      (WidgetTester tester) async {
    final fakeApi = FakePlaceReviewsApiClient(
      pagesByOffset: {
        0: const PlaceReviewsPage(
          placeId: 'dl-ho-xuan-huong',
          totalCount: 4,
          hasMore: true,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-1',
              sourceUrl: 'https://www.tiktok.com/@a/video/1',
              videoStreamUrl: 'https://cdn.example.com/streams/1.mp4',
              attribution: '@a (TikTok)',
              verificationStatus: ReviewVerificationStatus.verified,
              cleanedSummary: 'Sáng sớm mát mẻ.',
              highlightedFoods: [],
              costTips: [],
            ),
            ReviewFeedItem(
              reviewId: 'rev-2',
              sourceUrl: 'https://www.tiktok.com/@b/video/2',
              videoStreamUrl: 'https://cdn.example.com/streams/2.mp4',
              attribution: '@b (TikTok)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Hoàng hôn rất đẹp.',
              highlightedFoods: [],
              costTips: [],
            ),
          ],
        ),
        2: const PlaceReviewsPage(
          placeId: 'dl-ho-xuan-huong',
          totalCount: 4,
          hasMore: false,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-3',
              sourceUrl: 'https://www.youtube.com/watch?v=3',
              videoStreamUrl: 'https://cdn.example.com/streams/3.mp4',
              attribution: 'Kênh C (YouTube)',
              verificationStatus: ReviewVerificationStatus.verified,
              cleanedSummary: 'Đi bộ quanh hồ miễn phí.',
              highlightedFoods: [],
              costTips: ['Miễn phí'],
            ),
            ReviewFeedItem(
              reviewId: 'rev-4',
              sourceUrl: 'https://www.tiktok.com/@d/video/4',
              videoStreamUrl: 'https://cdn.example.com/streams/4.mp4',
              attribution: '@d (TikTok)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Dễ kết hợp đi chợ đêm.',
              highlightedFoods: [],
              costTips: [],
            ),
          ],
        ),
      },
    );
    final factory = FakeReviewVideoControllerFactory();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewVideoFeed(
            placeId: 'dl-ho-xuan-huong',
            placeName: 'Hồ Xuân Hương',
            reviewsApiClient: fakeApi,
            controllerFactory: factory,
            pageSize: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(fakeApi.requests, [(0, 2)]);
    expect(find.textContaining('@a (TikTok)'), findsOneWidget);

    // Swipe to page 1 (offset 0, item 2 of 2) -> triggers lazy prefetch of offset 2.
    await tester.drag(find.byType(PageView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(fakeApi.requests, [(0, 2), (2, 2)]);
    expect(find.textContaining('@b (TikTok)'), findsOneWidget);

    // Swipe to page 2 (from newly loaded page).
    await tester.drag(find.byType(PageView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.textContaining('Kênh C (YouTube)'), findsOneWidget);
    expect(find.text('3/4'), findsOneWidget);
    expect(
      factory.createdControllers.where((c) => !c.isDisposed),
      hasLength(1),
    );
  });

  testWidgets(
      'ReviewVideoFeed shows network-needed state and retry on fetch or playback failure while preserving source attribution',
      (WidgetTester tester) async {
    final fakeApi = FakePlaceReviewsApiClient(
      error: const ApiClientException('Mất kết nối mạng'),
      pagesByOffset: {
        0: const PlaceReviewsPage(
          placeId: 'dl-banh-mi-xiu-mai-bh',
          totalCount: 1,
          hasMore: false,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-net-1',
              sourceUrl: 'https://www.tiktok.com/@a/video/net1',
              videoStreamUrl: 'https://cdn.example.com/streams/net1.mp4',
              attribution: '@a (TikTok)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Quán ngon buổi sáng.',
              highlightedFoods: [],
              costTips: [],
            ),
          ],
        ),
      },
    );
    final factory = FakeReviewVideoControllerFactory(
      failingUrls: {'https://cdn.example.com/streams/net1.mp4'},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewVideoFeed(
            placeId: 'dl-banh-mi-xiu-mai-bh',
            placeName: 'Bánh Mì Xíu Mại Bé Linh',
            reviewsApiClient: fakeApi,
            controllerFactory: factory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Không thể tải Video Review — cần kết nối mạng'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Video Review cần kết nối mạng — không đảm bảo xem offline'),
      findsOneWidget,
    );

    // Recover network for metadata API, while video stream itself still requires network/fails.
    fakeApi.error = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(
      find.text('Cần kết nối mạng để phát Video Review'),
      findsOneWidget,
    );
    expect(find.textContaining('@a (TikTok)'), findsOneWidget);
    expect(find.text('https://www.tiktok.com/@a/video/net1'), findsOneWidget);

    await tester.tap(find.text('https://www.tiktok.com/@a/video/net1'));
    await tester.pump();
    expect(
      find.text('Đã sao chép link nguồn: https://www.tiktok.com/@a/video/net1'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Itinerary text renders without fetching Review videos, and tapping Xem Video Review switches to the Video tab filtered to that Place with the reset chip',
      (WidgetTester tester) async {
    const itinerary = Itinerary(
      destinationId: 'da-lat',
      destinationName: 'Đà Lạt',
      daysCount: 1,
      budgetMode: BudgetMode.saving,
      preferences: ['good_food'],
      currency: 'VND',
      totalEstCost: 30000,
      costBreakdown: CostBreakdown(
        food: 30000,
        tickets: 0,
        movement: 0,
        lodging: 0,
      ),
      estCostIsEstimate: true,
      costLabel:
          'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.',
      days: [
        ItineraryDay(
          dayNumber: 1,
          dayEstCost: 30000,
          costBreakdown: CostBreakdown(
            food: 30000,
            tickets: 0,
            movement: 0,
            lodging: 0,
          ),
          items: [
            ItineraryItem(
              order: 1,
              timeSlot: TimeSlot.lunch,
              placeId: 'dl-banh-mi-xiu-mai-bh',
              name: 'Bánh Mì Xíu Mại Bé Linh',
              placeType: PlaceType.eating,
              budgetTier: BudgetTier.saving,
              lat: 11.9389,
              lng: 108.4352,
              avgDurationMins: 35,
              estCost: 30000,
              priceMin: 25000,
              priceMax: 40000,
              movementEstCost: 0,
              movementMode: MovementMode.none,
              reviewSummary: PlaceReviewSummary(
                summary: 'Chén xíu mại nóng hổi ăn kèm bánh mì giòn.',
                chunkCount: 2,
                highlightedFoods: ['Bánh mì xíu mại chén'],
                costTips: ['25.000–35.000 VND'],
                experienceNotes: [],
                verificationStatus: ReviewVerificationStatus.unverified,
                sources: [
                  ReviewSource(
                    sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
                    attribution: '@dalatangi (TikTok)',
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );

    final fakeReviewsApi = FakePlaceReviewsApiClient(
      pagesByOffset: {
        0: const PlaceReviewsPage(
          placeId: 'dl-banh-mi-xiu-mai-bh',
          totalCount: 1,
          hasMore: false,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-dl-bm-1',
              sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
              videoStreamUrl: 'https://cdn.example.com/streams/731001.mp4',
              attribution: '@dalatangi (TikTok)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Chén xíu mại nóng hổi ăn kèm bánh mì giòn.',
              highlightedFoods: ['Bánh mì xíu mại chén'],
              costTips: ['25.000–35.000 VND'],
            ),
          ],
        ),
      },
    );
    final factory = FakeReviewVideoControllerFactory();

    await tester.pumpWidget(
      TravelApp(
        apiClient: const _StubItineraryApiClient(itinerary),
        reviewsApiClient: fakeReviewsApi,
        videoControllerFactory: factory,
      ),
    );

    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    // Itinerary text renders immediately with zero video network calls or controllers.
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(
      find.text('Chén xíu mại nóng hổi ăn kèm bánh mì giòn.'),
      findsOneWidget,
    );
    expect(fakeReviewsApi.requests, isEmpty);
    expect(factory.createdControllers, isEmpty);

    await tester.ensureVisible(find.text('Xem Video Review'));
    await tester.tap(find.text('Xem Video Review'));
    await tester.pumpAndSettle();

    // Switches the shell to the Video tab (no pushed route; menu bar stays visible).
    expect(
      tester
          .widget<LiquidGlassBottomBar>(find.byType(LiquidGlassBottomBar))
          .selectedTab,
      TravelTab.video,
    );
    expect(find.byType(LiquidGlassBottomBar).hitTestable(), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    // Single-Place mode with the reset chip back to the whole Destination.
    expect(fakeReviewsApi.requests, [(0, 5)]);
    expect(
      find.text('Video Review • Bánh Mì Xíu Mại Bé Linh'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('video-reset-destination-chip')).hitTestable(),
      findsOneWidget,
    );
    expect(
      find.textContaining('Video Review cần kết nối mạng — không đảm bảo xem offline'),
      findsOneWidget,
    );
    expect(factory.createdControllers, hasLength(1));
    expect(factory.createdControllers.single.isDisposed, false);

    // Leaving the Video tab disposes the active player.
    await tester.tap(find.byKey(const ValueKey('shell-tab-Trang chủ')));
    await tester.pumpAndSettle();

    expect(factory.createdControllers.single.isDisposed, true);
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
  });

  test('VideoPlayerSurfaceController fails safely to networkError without crashing and disposes cleanly', () async {
    final invalidController = const DefaultReviewVideoControllerFactory().create('not-a-valid-url');
    await invalidController.initialize();
    expect(invalidController.state, ReviewVideoPlaybackState.networkError);
    expect(invalidController.errorMessage, isNotNull);
    invalidController.dispose();
    expect(invalidController.isDisposed, true);

    final validUrlController = const DefaultReviewVideoControllerFactory()
        .create('https://www.tiktok.com/@dalatangi/video/731001');
    await validUrlController.initialize();
    expect(validUrlController.state, ReviewVideoPlaybackState.networkError);
    expect(validUrlController.errorMessage, isNotNull);
    validUrlController.dispose();
    expect(validUrlController.isDisposed, true);
  });

  testWidgets(
      'ReviewVideoFeed renders honest in-card preview without initializing VideoPlayer for webpage-only sourceUrl',
      (WidgetTester tester) async {
    final fakeApi = FakePlaceReviewsApiClient(
      pagesByOffset: {
        0: const PlaceReviewsPage(
          placeId: 'dl-banh-mi-xiu-mai-bh',
          totalCount: 1,
          hasMore: false,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-web-only',
              sourceUrl: 'https://www.youtube.com/watch?v=webpageOnly1',
              attribution: 'Dalat Review (YouTube)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Mở link video gốc trên trình duyệt để xem.',
              highlightedFoods: [],
              costTips: [],
            ),
          ],
        ),
      },
    );
    final factory = FakeReviewVideoControllerFactory();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewVideoFeed(
            placeId: 'dl-banh-mi-xiu-mai-bh',
            placeName: 'Bánh Mì Xíu Mại Bé Linh',
            reviewsApiClient: fakeApi,
            controllerFactory: factory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(factory.createdControllers, isEmpty);
    expect(find.text('Link video gốc (cần mạng để mở)'), findsOneWidget);
    expect(find.text('Sao chép link video gốc'), findsOneWidget);

    await tester.tap(find.text('Sao chép link video gốc'));
    await tester.pump();
    expect(
      find.text(
        'Đã sao chép link nguồn: https://www.youtube.com/watch?v=webpageOnly1',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'ReviewVideoFeed supports tap play/pause, mute toggle, and thin progress bar when video_stream_url is present',
      (WidgetTester tester) async {
    final fakeApi = FakePlaceReviewsApiClient(
      pagesByOffset: {
        0: const PlaceReviewsPage(
          placeId: 'dl-banh-mi-xiu-mai-bh',
          totalCount: 1,
          hasMore: false,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-stream-ctrl',
              sourceUrl: 'https://www.tiktok.com/@a/video/stream1',
              videoStreamUrl: 'https://cdn.example.com/streams/stream1.mp4',
              attribution: '@a (TikTok)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Quán ngon buổi sáng.',
              highlightedFoods: [],
              costTips: [],
            ),
          ],
        ),
      },
    );
    final factory = FakeReviewVideoControllerFactory();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewVideoFeed(
            placeId: 'dl-banh-mi-xiu-mai-bh',
            placeName: 'Bánh Mì Xíu Mại Bé Linh',
            reviewsApiClient: fakeApi,
            controllerFactory: factory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final controller = factory.createdControllers.single;
    expect(controller.isPlaying, isTrue);
    expect(controller.isMuted, isTrue, reason: 'every Review starts muted');

    // Thin bottom progress bar is rendered for stream playback.
    final progressFinder = find.byKey(const Key('video-playback-progress'));
    expect(progressFinder, findsOneWidget);
    final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
    expect(indicator.value, closeTo(controller.progress, 1e-4));

    // Tap video stage pauses, tap again resumes (wait past kDoubleTapTimeout).
    await tester.tap(find.byKey(const Key('video-stage-tap-target')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isFalse);

    await tester.tap(find.byKey(const Key('video-stage-tap-target')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isTrue);

    // Tap mute toggle unmutes and mutes.
    await tester.tap(find.byKey(const Key('video-mute-toggle')));
    await tester.pumpAndSettle();
    expect(controller.isMuted, isFalse);

    await tester.tap(find.byKey(const Key('video-mute-toggle')));
    await tester.pumpAndSettle();
    expect(controller.isMuted, isTrue);
  });

  testWidgets(
      'TravelApp Video tab streams Destination-wide reviews with lazy paging and disposes controller when switching tabs',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final fakeReviewsApi = FakePlaceReviewsApiClient(
      pagesByOffset: const {},
      destinationPagesByOffset: {
        'da-lat': {
          0: const DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 3,
            hasMore: true,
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
                reviewId: 'rev-dest-1',
                sourceUrl: 'https://www.tiktok.com/@dalatangi/video/1',
                videoStreamUrl: 'https://cdn.example.com/streams/dest1.mp4',
                attribution: '@dalatangi (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Xíu mại nóng ăn sáng rất hợp.',
                highlightedFoods: ['Xíu mại chén'],
                costTips: ['30.000 VND'],
                experienceNotes: ['Đi trước 8h sáng.'],
              ),
              ReviewFeedItem(
                placeId: 'dl-an-cafe',
                placeName: 'An Cafe',
                placeType: PlaceType.cafe,
                budgetTier: BudgetTier.saving,
                estCost: 45000,
                lat: 11.9410,
                lng: 108.4380,
                reviewId: 'rev-dest-2',
                sourceUrl: 'https://www.youtube.com/watch?v=ancafe2',
                attribution: 'Mê Cà Phê (YouTube)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Quán gỗ yên bình ngay trung tâm.',
                highlightedFoods: ['Cà phê phin'],
                costTips: ['45.000 VND'],
                experienceNotes: ['Nhiều cây xanh.'],
              ),
            ],
          ),
          2: const DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 3,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-ho-xuan-huong',
                placeName: 'Hồ Xuân Hương',
                placeType: PlaceType.sightseeing,
                budgetTier: BudgetTier.saving,
                estCost: 0,
                lat: 11.9404,
                lng: 108.4420,
                reviewId: 'rev-dest-3',
                sourceUrl: 'https://www.tiktok.com/@checkindalat/video/3',
                videoStreamUrl: 'https://cdn.example.com/streams/dest3.mp4',
                attribution: '@checkindalat (TikTok)',
                verificationStatus: ReviewVerificationStatus.verified,
                cleanedSummary: 'Đi bộ sáng sớm rất mát.',
                highlightedFoods: [],
                costTips: ['Miễn phí'],
                experienceNotes: ['Hoàng hôn rất đẹp.'],
              ),
            ],
          ),
        },
      },
    );
    final factory = FakeReviewVideoControllerFactory();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: const _StubItineraryApiClient(
            Itinerary(
              destinationId: 'da-lat',
              destinationName: 'Đà Lạt',
              daysCount: 1,
              budgetMode: BudgetMode.saving,
              preferences: [],
              currency: 'VND',
              totalEstCost: 0,
              costBreakdown: CostBreakdown(
                food: 0,
                tickets: 0,
                movement: 0,
                lodging: 0,
              ),
              estCostIsEstimate: true,
              costLabel: 'Ước tính tham khảo',
              days: [],
            ),
          ),
          reviewsApiClient: fakeReviewsApi,
          videoControllerFactory: factory,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Still on Trang chủ -> no Video feed calls yet.
    expect(fakeReviewsApi.destinationRequests, isEmpty);
    expect(factory.createdControllers, isEmpty);

    // Switch directly to Video tab without generating an Itinerary.
    await tester.tap(find.text('Video'));
    await tester.pumpAndSettle();

    expect(fakeReviewsApi.destinationRequests, [('da-lat', 0, 5)]);
    expect(find.text('Video Review • Đà Lạt'), findsOneWidget);
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(find.textContaining('30.000 VND'), findsWidgets);
    expect(factory.createdControllers, hasLength(1));
    expect(factory.createdControllers.single.isDisposed, isFalse);

    // Swipe to page 1 (webpage-only Rich Story Card) -> disposes stream controller, creates none, prefetches next page.
    await tester.drag(find.byType(PageView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(factory.createdControllers, hasLength(1));
    expect(factory.createdControllers.single.isDisposed, isTrue);
    expect(find.text('An Cafe'), findsOneWidget);
    expect(find.text('Link video gốc (cần mạng để mở)'), findsOneWidget);
    expect(fakeReviewsApi.destinationRequests, [('da-lat', 0, 5), ('da-lat', 2, 5)]);

    // Swipe to page 2 (from lazily loaded page 2).
    await tester.drag(find.byType(PageView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.text('Hồ Xuân Hương'), findsOneWidget);
    expect(find.text('3/3'), findsOneWidget);
    expect(factory.createdControllers, hasLength(2));
    expect(factory.createdControllers.last.isDisposed, isFalse);

    // Switching away from Video tab immediately disposes active controller.
    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    expect(factory.createdControllers.last.isDisposed, isTrue);
  });

  testWidgets(
      'ReviewVideoFeed opens frosted glass Review detail bottom sheet with experience_notes, verification badge, and copyable source/attribution',
      (WidgetTester tester) async {
    final fakeApi = FakePlaceReviewsApiClient(
      pagesByOffset: const {},
      destinationPagesByOffset: {
        'da-lat': {
          0: const DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 1,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-tiem-nuong-mo-do',
                placeName: 'Tiệm Nướng Mơ Đỏ',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.comfort,
                estCost: 300000,
                lat: 11.9522,
                lng: 108.4511,
                reviewId: 'rev-detail-1',
                sourceUrl: 'https://www.youtube.com/watch?v=modo001',
                attribution: 'Ghiền Đà Lạt (YouTube)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Đồ nướng đậm vị ngắm thung lũng đèn.',
                highlightedFoods: ['Bò tảng nướng'],
                costTips: ['Combo 250.000–350.000 VND/người'],
                experienceNotes: ['Nên đặt bàn sớm trước 18h.'],
              ),
            ],
          ),
        },
      },
    );
    final factory = FakeReviewVideoControllerFactory();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewVideoFeed(
            destinationId: 'da-lat',
            destinationName: 'Đà Lạt',
            reviewsApiClient: fakeApi,
            controllerFactory: factory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Rich Story Card rendered without VideoPlayerController.
    expect(factory.createdControllers, isEmpty);
    expect(find.text('Link video gốc (cần mạng để mở)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('video-detail-sheet-button-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('review-detail-glass-sheet')), findsOneWidget);
    expect(find.byType(GlassSurface), findsWidgets);
    expect(find.text('Bò tảng nướng'), findsOneWidget);
    expect(find.text('Combo 250.000–350.000 VND/người'), findsOneWidget);
    expect(find.text('Nên đặt bàn sớm trước 18h.'), findsOneWidget);
    expect(find.text('Chưa kiểm chứng'), findsWidgets);
    expect(find.textContaining('Ghiền Đà Lạt (YouTube)'), findsWidgets);
    expect(find.text('https://www.youtube.com/watch?v=modo001'), findsWidgets);
    expect(find.textContaining('11.9522, 108.4511'), findsNothing);

    await tester.tap(find.byKey(const Key('review-detail-copy-source')));
    await tester.pump();
    expect(
      find.text(
        'Đã sao chép nguồn & link: Ghiền Đà Lạt (YouTube) — https://www.youtube.com/watch?v=modo001',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'TravelApp Video tab supports single-Place filter mode with reset-to-Destination chip and offline retry',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final fakeReviewsApi = FakePlaceReviewsApiClient(
      pagesByOffset: {
        0: const PlaceReviewsPage(
          placeId: 'dl-banh-mi-xiu-mai-bh',
          totalCount: 1,
          hasMore: false,
          requiresNetwork: true,
          items: [
            ReviewFeedItem(
              reviewId: 'rev-place-only-1',
              sourceUrl: 'https://www.tiktok.com/@a/video/place1',
              attribution: '@a (TikTok)',
              verificationStatus: ReviewVerificationStatus.unverified,
              cleanedSummary: 'Review riêng cho Bé Linh.',
              highlightedFoods: ['Bánh mì xíu mại'],
              costTips: [],
              experienceNotes: ['Lên món nhanh.'],
            ),
          ],
        ),
      },
      destinationPagesByOffset: {
        'da-lat': {
          0: const DestinationReviewsPage(
            destinationId: 'da-lat',
            totalCount: 1,
            hasMore: false,
            requiresNetwork: true,
            items: [
              ReviewFeedItem(
                placeId: 'dl-ho-xuan-huong',
                placeName: 'Hồ Xuân Hương',
                placeType: PlaceType.sightseeing,
                budgetTier: BudgetTier.saving,
                estCost: 0,
                lat: 11.9404,
                lng: 108.4420,
                reviewId: 'rev-dest-after-reset',
                sourceUrl: 'https://www.tiktok.com/@b/video/dest1',
                attribution: '@b (TikTok)',
                verificationStatus: ReviewVerificationStatus.unverified,
                cleanedSummary: 'Review toàn Đà Lạt sau khi bỏ lọc.',
                highlightedFoods: [],
                costTips: [],
                experienceNotes: [],
              ),
            ],
          ),
        },
      },
    );
    final fakeDestinations = _StubDestinationsClient();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: const _StubItineraryApiClient(
            Itinerary(
              destinationId: 'da-lat',
              destinationName: 'Đà Lạt',
              daysCount: 1,
              budgetMode: BudgetMode.saving,
              preferences: [],
              currency: 'VND',
              totalEstCost: 0,
              costBreakdown: CostBreakdown(
                food: 0,
                tickets: 0,
                movement: 0,
                lodging: 0,
              ),
              estCostIsEstimate: true,
              costLabel: 'Ước tính tham khảo',
              days: [],
            ),
          ),
          reviewsApiClient: fakeReviewsApi,
          destinationsApiClient: fakeDestinations,
          videoControllerFactory: FakeReviewVideoControllerFactory(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open single-Place Video from Khám phá.
    await tester.tap(find.text('Khám phá'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('explore-place-video-dl-banh-mi-xiu-mai-bh')),
    );
    await tester.tap(
      find.byKey(const Key('explore-place-video-dl-banh-mi-xiu-mai-bh')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Video Review • Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(find.text('Review riêng cho Bé Linh.'), findsOneWidget);
    expect(
      find.byKey(const Key('video-reset-destination-chip')),
      findsOneWidget,
    );

    // Tap reset-to-Destination chip -> switches to Destination-wide feed.
    await tester.tap(find.byKey(const Key('video-reset-destination-chip')));
    await tester.pumpAndSettle();

    expect(find.text('Video Review • Đà Lạt'), findsOneWidget);
    expect(find.text('Review toàn Đà Lạt sau khi bỏ lọc.'), findsOneWidget);
    expect(
      find.byKey(const Key('video-reset-destination-chip')),
      findsNothing,
    );

    // Verify offline error + retry on Destination Video feed with a fresh TravelApp instance.
    final offlineApi = FakePlaceReviewsApiClient(
      pagesByOffset: const {},
      destinationPagesByOffset: fakeReviewsApi.destinationPagesByOffset,
      error: const ApiClientException('Offline'),
    );
    await tester.pumpWidget(
      MediaQuery(
        key: const ValueKey('offline-video-shell-root'),
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: const _StubItineraryApiClient(
            Itinerary(
              destinationId: 'da-lat',
              destinationName: 'Đà Lạt',
              daysCount: 1,
              budgetMode: BudgetMode.saving,
              preferences: [],
              currency: 'VND',
              totalEstCost: 0,
              costBreakdown: CostBreakdown(
                food: 0,
                tickets: 0,
                movement: 0,
                lodging: 0,
              ),
              estCostIsEstimate: true,
              costLabel: 'Ước tính tham khảo',
              days: [],
            ),
          ),
          reviewsApiClient: offlineApi,
          videoControllerFactory: FakeReviewVideoControllerFactory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Video'));
    await tester.pumpAndSettle();

    expect(
      find.text('Không thể tải Video Review — cần kết nối mạng'),
      findsOneWidget,
    );
    offlineApi.error = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Review toàn Đà Lạt sau khi bỏ lọc.'), findsOneWidget);
  });

  testWidgets(
      'ReviewFeedItem.resolvePlaceSummary never invents synthetic 45 phút or 1 review count, and Place cards omit zero duration/review counts',
      (WidgetTester tester) async {
    const feedItem = ReviewFeedItem(
      reviewId: 'rev-no-fallback',
      sourceUrl: 'https://www.tiktok.com/@a/video/1',
      attribution: '@a (TikTok)',
      verificationStatus: ReviewVerificationStatus.unverified,
      cleanedSummary: 'Ngon bổ rẻ.',
      highlightedFoods: [],
      costTips: [],
      placeId: 'dl-no-fallback',
      placeName: 'Quán Chưa Có Duration',
      placeType: PlaceType.eating,
      budgetTier: BudgetTier.saving,
      estCost: 35000,
      lat: 11.94,
      lng: 108.44,
    );

    final resolved = feedItem.resolvePlaceSummary();
    expect(resolved, isNotNull);
    expect(resolved!.avgDurationMins, isNull);
    expect(resolved.priceMin, isNull);
    expect(resolved.priceMax, isNull);
    expect(resolved.verifiedReviewCount, isNull);
    expect(resolved.unverifiedReviewCount, isNull);

    final favoriteStore = InMemoryFavoritePlacesStore();
    await favoriteStore.saveFavorite(
      FavoritePlace.fromPlaceSummary(resolved, destinationName: 'Đà Lạt'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PlaceSummaryHeaderAndMeta(place: resolved),
              Expanded(
                child: SavedItinerariesScreen(
                  snapshotStore: InMemoryItinerarySnapshotStore(),
                  favoritePlacesStore: favoriteStore,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('45 phút'), findsNothing);
    expect(find.textContaining('0 phút'), findsNothing);
    expect(find.textContaining('Review:'), findsNothing);
    expect(find.text('Chưa kiểm chứng'), findsNWidgets(2));
  });
}

class _StubDestinationsClient implements DestinationsApiClient {
  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    return const DestinationsPage(
      offset: 0,
      limit: 20,
      totalCount: 1,
      hasMore: false,
      items: [
        DestinationSummary(
          destinationId: 'da-lat',
          name: 'Đà Lạt',
          province: 'Lâm Đồng',
          placeCount: 1,
          verifiedReviewCount: 0,
          unverifiedReviewCount: 1,
        ),
      ],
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
    return const PlacesPage(
      destinationId: 'da-lat',
      offset: 0,
      limit: 20,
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
    );
  }
}
