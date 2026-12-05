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

const _bunBo = PlaceSummary(
  placeId: 'dl-bun-bo',
  name: 'Quán Bún Bò Mẫu',
  placeType: PlaceType.eating,
  budgetTier: BudgetTier.saving,
  estCost: 40000,
  priceMin: 30000,
  priceMax: 50000,
  avgDurationMins: 40,
  lat: 11.9416,
  lng: 108.4419,
  verifiedReviewCount: 0,
  unverifiedReviewCount: 1,
  verificationStatus: ReviewVerificationStatus.unverified,
);

const _caPhe = PlaceSummary(
  placeId: 'dl-ca-phe',
  name: 'Tiệm Cà Phê Mẫu',
  placeType: PlaceType.cafe,
  budgetTier: BudgetTier.moderate,
  estCost: 60000,
  priceMin: 50000,
  priceMax: 80000,
  avgDurationMins: 60,
  lat: 11.9557,
  lng: 108.4648,
  verifiedReviewCount: 0,
  unverifiedReviewCount: 1,
  verificationStatus: ReviewVerificationStatus.unverified,
);

const _review = ReviewFeedItem(
  reviewId: 'rev-1',
  sourceUrl: 'https://example.com/du_lieu_mau/video/1',
  attribution: '@du_lieu_mau',
  verificationStatus: ReviewVerificationStatus.unverified,
  cleanedSummary: 'Nước dùng đậm đà.',
  highlightedFoods: ['Bún bò'],
  costTips: ['40.000 VND'],
  placeId: 'dl-bun-bo',
  placeName: 'Quán Bún Bò Mẫu',
  placeType: PlaceType.sightseeing,
  budgetTier: BudgetTier.comfort,
  // A BudgetTier label is only shown next to a known price.
  estCost: 40000,
  lat: 11.9416,
  lng: 108.4419,
);

ItineraryItem _item(int order, TimeSlot slot, PlaceSummary place,
        MovementMode mode, int movementCost) =>
    ItineraryItem(
      order: order,
      timeSlot: slot,
      placeId: place.placeId,
      name: place.name,
      placeType: place.placeType,
      budgetTier: place.budgetTier,
      lat: place.lat,
      lng: place.lng,
  avgDurationMins: place.avgDurationMins!,
  estCost: place.estCost!,
  priceMin: place.priceMin!,
  priceMax: place.priceMax!,
      movementEstCost: movementCost,
      movementMode: mode,
      distanceFromPrevKm: order == 1 ? null : 1.2,
      clusterId: 0,
    );

final _itinerary = Itinerary(
  destinationId: 'da-lat',
  destinationName: 'Đà Lạt',
  daysCount: 1,
  budgetMode: BudgetMode.saving,
  preferences: const ['good_food'],
  currency: 'VND',
  totalEstCost: 135000,
  costBreakdown:
      const CostBreakdown(food: 100000, tickets: 0, movement: 35000, lodging: 0),
  estCostIsEstimate: true,
  costLabel: 'Chi phí ước tính tham khảo, không phải giá cam kết.',
  days: [
    ItineraryDay(
      dayNumber: 1,
      dayEstCost: 135000,
      costBreakdown: const CostBreakdown(
          food: 100000, tickets: 0, movement: 35000, lodging: 0),
      items: [
        _item(1, TimeSlot.morning, _bunBo, MovementMode.none, 0),
        _item(2, TimeSlot.afternoon, _caPhe, MovementMode.motorbike, 15000),
        _item(3, TimeSlot.evening, _bunBo, MovementMode.privateCar, 20000),
      ],
    ),
  ],
);

class _FakeApi
    implements ItineraryApiClient, DestinationsApiClient, PlaceReviewsApiClient {
  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async =>
      _itinerary;

  @override
  Future<DestinationsPage> fetchDestinations(
          {int offset = 0, int limit = 20}) async =>
      const DestinationsPage(
        offset: 0,
        limit: 20,
        totalCount: 1,
        hasMore: false,
        items: [
          DestinationSummary(
            destinationId: 'da-lat',
            name: 'Đà Lạt',
            province: 'Lâm Đồng',
            placeCount: 2,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 2,
          ),
        ],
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
        totalCount: 2,
        hasMore: false,
        items: const [_bunBo, _caPhe],
      );

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(String placeId,
          {int offset = 0, int limit = 5}) async =>
      PlaceReviewsPage(
        placeId: placeId,
        totalCount: 1,
        hasMore: false,
        requiresNetwork: true,
        items: const [_review],
      );

  @override
  Future<DestinationReviewsPage> fetchDestinationReviews(String destinationId,
          {int offset = 0, int limit = 5}) async =>
      DestinationReviewsPage(
        destinationId: destinationId,
        totalCount: 1,
        hasMore: false,
        requiresNetwork: true,
        items: const [_review],
      );
}

class _SilentController extends ReviewVideoSurfaceController {
  _SilentController(this.sourceUrl);

  @override
  final String sourceUrl;
  @override
  ReviewVideoPlaybackState get state => ReviewVideoPlaybackState.ready;
  @override
  String? get errorMessage => null;
  @override
  bool get isPlaying => false;
  @override
  bool get isMuted => true;
  @override
  double get progress => 0;
  @override
  bool isDisposed = false;

  @override
  Future<void> initialize() async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> setMuted(bool muted) async {}
  @override
  Widget buildVideoSurface(BuildContext context) => const SizedBox.shrink();
  @override
  void dispose() {
    isDisposed = true;
    super.dispose();
  }
}

class _SilentControllerFactory implements ReviewVideoControllerFactory {
  @override
  ReviewVideoSurfaceController create(String sourceUrl) =>
      _SilentController(sourceUrl);
}

/// Every string currently painted on screen (offstage tabs excluded).
List<String> _visibleTexts(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((w) => w.text.toPlainText())
    .toList();

final _rawValues = RegExp(
  r'\b(saving|comfort|moderate|eating|sightseeing|lodging|cafe|morning|lunch|'
  r'afternoon|evening|night|none|walking|motorbike|private_car)\b',
);
final _englishDomainTerms = RegExp(
  r'\b(Place|Places|Destination|Itinerary|BudgetMode|BudgetTier|PlaceType|Tier|DB|PostGIS)\b',
);
// Coordinates like 11.9416; VND amounts (135.000) have exactly 3 digits per group.
final _coordinates = RegExp(r'\d{1,3}\.\d{4,}');

void _expectNoRawValues(WidgetTester tester, String screen) {
  for (final text in _visibleTexts(tester)) {
    expect(text, isNot(matches(_rawValues)), reason: '$screen: "$text"');
    expect(text, isNot(matches(_englishDomainTerms)), reason: '$screen: "$text"');
    expect(text, isNot(matches(_coordinates)), reason: '$screen: "$text"');
    expect(text, isNot(contains('Cụm')), reason: '$screen: "$text"');
    expect(text, isNot(contains('đoạn Review')), reason: '$screen: "$text"');
  }
}

bool _shows(WidgetTester tester, String label) =>
    _visibleTexts(tester).any((t) => t.contains(label));

void _expectLabels(WidgetTester tester, String screen, List<String> labels) {
  for (final label in labels) {
    expect(_shows(tester, label), isTrue,
        reason: '$screen should show "$label"\n${_visibleTexts(tester).join('\n')}');
  }
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(ValueKey('shell-tab-$label')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'every tab shows Vietnamese labels for BudgetMode, BudgetTier, PlaceType, TimeSlot and MovementMode with no raw values, coordinates or cluster ids',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeApi();
    final favorites = InMemoryFavoritePlacesStore();
    await favorites.saveFavorite(
        FavoritePlace.fromPlaceSummary(_bunBo, destinationName: 'Đà Lạt'));

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: api,
          destinationsApiClient: api,
          reviewsApiClient: api,
          videoControllerFactory: _SilentControllerFactory(),
          snapshotStore: InMemoryItinerarySnapshotStore(),
          favoritePlacesStore: favorites,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Trang chủ before generating: BudgetMode choice + BudgetTier filter chips.
    _expectLabels(tester, 'Trang chủ', ['Tiết kiệm', 'Thoải mái']);
    _expectNoRawValues(tester, 'Trang chủ');

    final generate = find.text('Tạo lịch trình');
    await tester.ensureVisible(generate);
    await tester.tap(generate);
    await tester.pumpAndSettle();

    _expectLabels(tester, 'Trang chủ', [
      'lịch trình',
      'Buổi sáng',
      'Buổi chiều',
      'Buổi tối',
      'Ăn uống',
      'Cà phê',
      'Mức giá: Rẻ',
      'Mức giá: Vừa',
      'Xe máy',
      'Ô tô riêng',
    ]);
    _expectNoRawValues(tester, 'Trang chủ');

    final save = find.text('Lưu offline');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    await _openTab(tester, 'Bản đồ');
    _expectLabels(tester, 'Bản đồ', ['Mức giá', 'Rẻ', 'Vừa', 'Cao', 'Ăn uống']);
    _expectNoRawValues(tester, 'Bản đồ');

    await _openTab(tester, 'Video');
    _expectLabels(tester, 'Video', ['Tham quan', 'Mức giá: Cao']);
    _expectNoRawValues(tester, 'Video');

    await _openTab(tester, 'Khám phá');
    _expectLabels(
        tester, 'Khám phá', ['Điểm đến', 'Cà phê', 'Mức giá: Vừa', 'Mức giá: Rẻ']);
    _expectNoRawValues(tester, 'Khám phá');

    await _openTab(tester, 'Đã lưu');
    _expectLabels(tester, 'Đã lưu', ['Tiết kiệm', 'Ăn uống', 'Mức giá: Rẻ']);
    _expectNoRawValues(tester, 'Đã lưu');
  });
}
