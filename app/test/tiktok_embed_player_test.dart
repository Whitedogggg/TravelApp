import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';

ReviewFeedItem _tiktok(String id, String placeId, String placeName) =>
    ReviewFeedItem(
      reviewId: 'rev-$id',
      sourceUrl: 'https://www.tiktok.com/@creator/video/$id',
      embedId: id,
      thumbnailUrl: 'https://p16.tiktokcdn.com/$id.jpg',
      attribution: '@creator (TikTok)',
      verificationStatus: ReviewVerificationStatus.unverified,
      cleanedSummary: '',
      highlightedFoods: const [],
      costTips: const [],
      placeId: placeId,
      placeName: placeName,
      placeType: PlaceType.sightseeing,
      budgetTier: BudgetTier.saving,
      lat: 11.94,
      lng: 108.44,
    );

final _items = [
  _tiktok('7300000000000000001', 'dl-ho-xuan-huong', 'Hồ Xuân Hương'),
  _tiktok('7300000000000000002', 'dl-cho-da-lat', 'Chợ Đà Lạt'),
];

class _FakeApi
    implements ItineraryApiClient, DestinationsApiClient, PlaceReviewsApiClient {
  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) =>
      throw UnimplementedError();

  @override
  Future<DestinationsPage> fetchDestinations(
          {int offset = 0, int limit = 20}) async =>
      const DestinationsPage(
        offset: 0,
        limit: 20,
        totalCount: 0,
        hasMore: false,
        items: [],
      );

  @override
  Future<PlacesPage> listDestinationPlaces(String destinationId,
          {int offset = 0,
          int limit = 20,
          PlaceType? placeType,
          BudgetTier? budgetTier}) async =>
      PlacesPage(
        destinationId: destinationId,
        offset: 0,
        limit: limit,
        totalCount: 0,
        hasMore: false,
        items: const [],
      );

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(String placeId,
          {int offset = 0, int limit = 5}) async =>
      PlaceReviewsPage(
        placeId: placeId,
        totalCount: 0,
        hasMore: false,
        requiresNetwork: true,
        items: const [],
      );

  @override
  Future<DestinationReviewsPage> fetchDestinationReviews(String destinationId,
          {int offset = 0, int limit = 5}) async =>
      DestinationReviewsPage(
        destinationId: destinationId,
        totalCount: _items.length,
        hasMore: false,
        requiresNetwork: true,
        items: offset == 0 ? _items : const [],
      );
}

/// Stands in for the WebView embed player: records the commands it receives.
class _FakeEmbedController extends ReviewVideoSurfaceController {
  _FakeEmbedController(this.sourceUrl, {required this.fail});

  @override
  final String sourceUrl;
  final bool fail;
  final List<String> commands = [];

  ReviewVideoPlaybackState _state = ReviewVideoPlaybackState.idle;
  bool _isPlaying = false;
  bool _isMuted = false;
  @override
  bool isDisposed = false;

  @override
  ReviewVideoPlaybackState get state => _state;
  @override
  String? get errorMessage => fail ? 'offline' : null;
  @override
  bool get isPlaying => _isPlaying;
  @override
  bool get isMuted => _isMuted;
  @override
  double get progress => 0;

  @override
  Future<void> initialize() async {
    _state = fail
        ? ReviewVideoPlaybackState.networkError
        : ReviewVideoPlaybackState.ready;
    _isPlaying = !fail;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    commands.add('play');
    _isPlaying = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    commands.add('pause');
    _isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> setMuted(bool muted) async {
    commands.add(muted ? 'mute' : 'unMute');
    _isMuted = muted;
    notifyListeners();
  }

  @override
  Widget buildVideoSurface(BuildContext context) =>
      const SizedBox.expand(key: Key('fake-embed-player'));

  @override
  void dispose() {
    isDisposed = true;
    super.dispose();
  }
}

class _FakeEmbedFactory implements ReviewVideoControllerFactory {
  _FakeEmbedFactory({this.fail = false});

  final bool fail;
  final List<_FakeEmbedController> created = [];

  Iterable<_FakeEmbedController> get live => created.where((c) => !c.isDisposed);

  @override
  ReviewVideoSurfaceController create(String sourceUrl) {
    final controller = _FakeEmbedController(sourceUrl, fail: fail);
    created.add(controller);
    return controller;
  }
}

Future<InMemoryFavoritePlacesStore> _pumpVideoTab(
  WidgetTester tester,
  _FakeEmbedFactory factory,
) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final api = _FakeApi();
  final favorites = InMemoryFavoritePlacesStore();
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: TravelApp(
        apiClient: api,
        destinationsApiClient: api,
        reviewsApiClient: api,
        videoControllerFactory: factory,
        snapshotStore: InMemoryItinerarySnapshotStore(),
        favoritePlacesStore: favorites,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('shell-tab-Video')));
  await tester.pumpAndSettle();
  return favorites;
}

void main() {
  test('ReviewFeedItem reads embed_id from the review feed', () {
    final item = ReviewFeedItem.fromJson({
      'review_id': 'r1',
      'source_url': 'https://www.tiktok.com/@creator/video/7300000000000000001',
      'embed_id': '7300000000000000001',
      'attribution': '@creator (TikTok)',
      'verification_status': 'unverified',
    });
    expect(item.embedId, '7300000000000000001');
  });

  test('embed URL targets the official TikTok player with related videos off',
      () {
    final uri = Uri.parse(tiktokEmbedPlayerUrl('7300000000000000001')!);
    expect(uri.scheme, 'https');
    expect(uri.host, 'www.tiktok.com');
    expect(uri.path, '/player/v1/7300000000000000001');
    expect(uri.queryParameters['rel'], '0');
    expect(uri.queryParameters['autoplay'], '1');
    // Ids come from the server; anything but digits is never interpolated.
    expect(tiktokEmbedPlayerUrl('123"><script>'), isNull);
  });

  testWidgets(
      'Video tab creates exactly one muted embed player for the active TikTok Review, swaps it on swipe and disposes it on tab leave',
      (tester) async {
    final factory = _FakeEmbedFactory();
    await _pumpVideoTab(tester, factory);

    expect(factory.created, hasLength(1));
    final first = factory.created.single;
    expect(first.sourceUrl, tiktokEmbedPlayerUrl('7300000000000000001'));
    expect(first.isMuted, isTrue);
    expect(find.byKey(const Key('fake-embed-player')), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(first.isDisposed, isTrue);
    expect(factory.created, hasLength(2));
    expect(factory.created[1].sourceUrl,
        tiktokEmbedPlayerUrl('7300000000000000002'));
    expect(factory.live, hasLength(1));

    await tester.tap(find.byKey(const ValueKey('shell-tab-Trang chủ')));
    await tester.pumpAndSettle();
    expect(factory.live, isEmpty);
  });

  testWidgets(
      'tap toggles play/pause, the mute button unmutes, and double-tap saves the FavoritePlace without touching playback',
      (tester) async {
    final factory = _FakeEmbedFactory();
    final favorites = await _pumpVideoTab(tester, factory);
    final player = factory.created.single;
    final surface = find.byKey(const Key('video-card-gesture-surface-0'));

    await tester.tap(surface);
    await tester.pump(const Duration(milliseconds: 350));
    expect(player.isPlaying, isFalse);
    await tester.tap(surface);
    await tester.pump(const Duration(milliseconds: 350));
    expect(player.isPlaying, isTrue);

    await tester.tap(find.byKey(const Key('video-mute-toggle')));
    await tester.pump();
    expect(player.isMuted, isFalse);

    player.commands.clear();
    await tester.tap(surface);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(surface);
    await tester.pumpAndSettle();
    expect(player.commands, isEmpty);
    expect(player.isPlaying, isTrue);
    expect(
      (await favorites.listFavorites()).map((f) => f.placeId),
      ['dl-ho-xuan-huong'],
    );
  });

  testWidgets(
      'offline or player error renders the Rich Story Card with the original link',
      (tester) async {
    final factory = _FakeEmbedFactory(fail: true);
    await _pumpVideoTab(tester, factory);

    expect(find.byKey(const Key('fake-embed-player')), findsNothing);
    expect(find.byKey(const Key('video-rich-card-open-source')), findsOneWidget);
    expect(find.text('https://www.tiktok.com/@creator/video/7300000000000000001'),
        findsOneWidget);
  });
}
