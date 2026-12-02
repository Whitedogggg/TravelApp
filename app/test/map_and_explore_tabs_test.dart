import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/widgets/itinerary_route_map.dart';

class _FakeMapExploreApiClient
    implements
        ItineraryApiClient,
        DestinationsApiClient,
        PlaceReviewsApiClient {
  _FakeMapExploreApiClient({
    required this.itineraryToReturn,
    required this.destinationsByOffset,
    required this.placesByDestinationAndOffset,
    this.reviewsByPlaceId = const {},
  });

  final Itinerary itineraryToReturn;
  final Map<int, DestinationsPage> destinationsByOffset;
  final Map<String, Map<int, PlacesPage>> placesByDestinationAndOffset;
  final Map<String, PlaceReviewsPage> reviewsByPlaceId;

  final List<GenerateItineraryRequest> generateRequests = [];
  final List<(int offset, int limit)> destinationRequests = [];
  final List<({String destinationId, int offset, int limit, PlaceType? placeType, BudgetTier? budgetTier})>
      placeRequests = [];
  final List<String> reviewPlaceRequests = [];

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    generateRequests.add(request);
    return Itinerary(
      destinationId: itineraryToReturn.destinationId,
      destinationName: itineraryToReturn.destinationName,
      daysCount: request.days,
      budgetMode: request.budgetMode,
      preferences: request.preferences,
      currency: itineraryToReturn.currency,
      totalEstCost: itineraryToReturn.totalEstCost,
      costBreakdown: itineraryToReturn.costBreakdown,
      estCostIsEstimate: itineraryToReturn.estCostIsEstimate,
      costLabel: itineraryToReturn.costLabel,
      sourceQualityNote: itineraryToReturn.sourceQualityNote,
      days: itineraryToReturn.days,
    );
  }

  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    destinationRequests.add((offset, limit));
    return destinationsByOffset[offset] ??
        const DestinationsPage(
          offset: 0,
          limit: 20,
          totalCount: 0,
          hasMore: false,
          items: [],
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
    placeRequests.add((
      destinationId: destinationId,
      offset: offset,
      limit: limit,
      placeType: placeType,
      budgetTier: budgetTier,
    ));
    final page = placesByDestinationAndOffset[destinationId]?[offset];
    if (page == null) {
      return PlacesPage(
        destinationId: destinationId,
        offset: offset,
        limit: limit,
        totalCount: 0,
        hasMore: false,
        items: const [],
      );
    }
    final filtered = page.items.where((place) {
      if (placeType != null && place.placeType != placeType) return false;
      if (budgetTier != null && place.budgetTier != budgetTier) return false;
      return true;
    }).toList();
    return PlacesPage(
      destinationId: page.destinationId,
      offset: page.offset,
      limit: page.limit,
      totalCount: (placeType != null || budgetTier != null)
          ? filtered.length
          : page.totalCount,
      hasMore: (placeType != null || budgetTier != null) ? false : page.hasMore,
      sourceQualityNote: page.sourceQualityNote,
      items: filtered,
    );
  }

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(
    String placeId, {
    int offset = 0,
    int limit = 5,
  }) async {
    reviewPlaceRequests.add(placeId);
    return reviewsByPlaceId[placeId] ??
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
    return DestinationReviewsPage(
      destinationId: destinationId,
      totalCount: 0,
      hasMore: false,
      requiresNetwork: true,
      items: const [],
    );
  }
}

_FakeMapExploreApiClient _buildFakeClient() {
  const dalatPlacesPage0 = PlacesPage(
    destinationId: 'da-lat',
    offset: 0,
    limit: 2,
    totalCount: 3,
    hasMore: true,
    sourceQualityNote:
        'Lưu ý chất lượng nguồn: Một số Place tại Đà Lạt chưa kiểm chứng.',
    items: [
      PlaceSummary(
        placeId: 'dl-ho-xuan-huong',
        name: 'Hồ Xuân Hương',
        placeType: PlaceType.sightseeing,
        budgetTier: BudgetTier.saving,
        estCost: 0,
        priceMin: 0,
        priceMax: 0,
        avgDurationMins: 60,
        lat: 11.9416,
        lng: 108.4419,
        verifiedReviewCount: 1,
        unverifiedReviewCount: 0,
        verificationStatus: ReviewVerificationStatus.verified,
      ),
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
        unverifiedReviewCount: 2,
        verificationStatus: ReviewVerificationStatus.unverified,
      ),
    ],
  );

  const dalatPlacesPage1 = PlacesPage(
    destinationId: 'da-lat',
    offset: 2,
    limit: 2,
    totalCount: 3,
    hasMore: false,
    items: [
      PlaceSummary(
        placeId: 'dl-tu-mo-to-cafe',
        name: 'Tiệm Cà Phê Túi Mơ To',
        placeType: PlaceType.cafe,
        budgetTier: BudgetTier.moderate,
        estCost: 65000,
        priceMin: 55000,
        priceMax: 85000,
        avgDurationMins: 75,
        lat: 11.9557,
        lng: 108.4648,
        verifiedReviewCount: 0,
        unverifiedReviewCount: 1,
        verificationStatus: ReviewVerificationStatus.unverified,
      ),
    ],
  );

  const hanoiPlacesPage0 = PlacesPage(
    destinationId: 'ha-noi',
    offset: 0,
    limit: 2,
    totalCount: 1,
    hasMore: false,
    sourceQualityNote:
        'Lưu ý chất lượng nguồn: Dữ liệu Review Hà Nội đang là nguồn tham khảo chưa kiểm chứng.',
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
        unverifiedReviewCount: 3,
        verificationStatus: ReviewVerificationStatus.unverified,
      ),
    ],
  );

  const sampleItinerary = Itinerary(
    destinationId: 'da-lat',
    destinationName: 'Đà Lạt',
    daysCount: 2,
    budgetMode: BudgetMode.saving,
    preferences: ['good_food'],
    currency: 'VND',
    totalEstCost: 42000,
    costBreakdown: CostBreakdown(
      food: 30000,
      tickets: 0,
      movement: 12000,
      lodging: 0,
    ),
    estCostIsEstimate: true,
    costLabel:
        'Chi phí ước tính tham khảo (dữ liệu Place trong DB), không phải giá cam kết.',
    days: [
      ItineraryDay(
        dayNumber: 1,
        dayEstCost: 42000,
        costBreakdown: CostBreakdown(
          food: 30000,
          tickets: 0,
          movement: 12000,
          lodging: 0,
        ),
        items: [
          ItineraryItem(
            order: 1,
            timeSlot: TimeSlot.morning,
            placeId: 'dl-ho-xuan-huong',
            name: 'Hồ Xuân Hương',
            placeType: PlaceType.sightseeing,
            budgetTier: BudgetTier.saving,
            lat: 11.9416,
            lng: 108.4419,
            avgDurationMins: 60,
            estCost: 0,
            priceMin: 0,
            priceMax: 0,
            movementEstCost: 0,
            movementMode: MovementMode.none,
            clusterId: 0,
          ),
          ItineraryItem(
            order: 2,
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
            movementEstCost: 12000,
            movementMode: MovementMode.motorbike,
            distanceFromPrevKm: 0.79,
            clusterId: 0,
          ),
        ],
      ),
    ],
  );

  return _FakeMapExploreApiClient(
    itineraryToReturn: sampleItinerary,
    destinationsByOffset: const {
      0: DestinationsPage(
        offset: 0,
        limit: 1,
        totalCount: 2,
        hasMore: true,
        items: [
          DestinationSummary(
            destinationId: 'da-lat',
            name: 'Đà Lạt',
            province: 'Lâm Đồng',
            placeCount: 3,
            verifiedReviewCount: 1,
            unverifiedReviewCount: 3,
          ),
        ],
      ),
      1: DestinationsPage(
        offset: 1,
        limit: 1,
        totalCount: 2,
        hasMore: false,
        items: [
          DestinationSummary(
            destinationId: 'ha-noi',
            name: 'Hà Nội',
            province: 'Hà Nội',
            placeCount: 1,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 3,
          ),
        ],
      ),
    },
    placesByDestinationAndOffset: const {
      'da-lat': {
        0: dalatPlacesPage0,
        2: dalatPlacesPage1,
      },
      'ha-noi': {
        0: hanoiPlacesPage0,
      },
    },
    reviewsByPlaceId: const {
      'hn-pho-bat-dan': PlaceReviewsPage(
        placeId: 'hn-pho-bat-dan',
        totalCount: 1,
        hasMore: false,
        requiresNetwork: true,
        items: [
          ReviewFeedItem(
            reviewId: 'rev-hn-1',
            sourceUrl: 'https://www.tiktok.com/@foodtour/video/123',
            attribution: '@foodtour • TikTok',
            cleanedSummary: 'Nước dùng thanh, thịt bò mềm.',
            highlightedFoods: ['Phở tái nạm'],
            costTips: ['55.000đ/tô'],
            verificationStatus: ReviewVerificationStatus.unverified,
          ),
        ],
      ),
    },
  );
}

void main() {
  testWidgets(
      'Bản đồ tab works before Itinerary generation with Destination Places, Glassmorphism filters, and quick generate CTA',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _buildFakeClient();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: client,
          destinationsApiClient: client,
          reviewsApiClient: client,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch directly to Bản đồ before generating any Itinerary on Trang chủ.
    await tester.tap(find.text('Bản đồ'));
    await tester.pumpAndSettle();

    expect(find.text('Bản đồ • Đà Lạt'), findsOneWidget);
    expect(find.text('Bộ lọc Place DB:'), findsOneWidget);
    // Grounded DB Place markers appear immediately for the active Destination.
    expect(find.byKey(const Key('destination-place-marker-dl-ho-xuan-huong')),
        findsOneWidget);
    expect(
        find.byKey(const Key('destination-place-marker-dl-banh-mi-xiu-mai-bh')),
        findsOneWidget);

    // Tap a grounded Place marker to inspect its DB coordinates & avg_duration_mins.
    await tester.tap(
        find.byKey(const Key('destination-place-marker-dl-banh-mi-xiu-mai-bh')));
    await tester.pumpAndSettle();
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsWidgets);
    expect(find.textContaining('35 phút'), findsOneWidget);
    expect(find.textContaining('11.9389, 108.4352'), findsOneWidget);
    expect(find.text('Chưa kiểm chứng'), findsWidgets);

    // Select PostGIS radius + PlaceType + BudgetTier filters and tap quick generate CTA.
    await tester.ensureVisible(find.byKey(const Key('map-filter-radius-5')));
    await tester.tap(find.byKey(const Key('map-filter-radius-5')));
    await tester.ensureVisible(find.byKey(const Key('map-filter-type-eating')));
    await tester.tap(find.byKey(const Key('map-filter-type-eating')));
    await tester.ensureVisible(find.byKey(const Key('map-filter-tier-saving')));
    await tester.tap(find.byKey(const Key('map-filter-tier-saving')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('map-quick-generate-cta')));
    await tester.tap(find.byKey(const Key('map-quick-generate-cta')));
    await tester.pumpAndSettle();

    expect(client.generateRequests, hasLength(1));
    expect(client.generateRequests.single.destinationId, 'da-lat');
    expect(client.generateRequests.single.radiusKm, 5.0);
    expect(client.generateRequests.single.placeTypes, [PlaceType.eating]);
    expect(client.generateRequests.single.budgetTiers, [BudgetTier.saving]);

    // Bản đồ upgrades to ordered ItineraryRouteMap preserving markers 1..N and polylines.
    expect(find.byType(ItineraryRouteMap), findsOneWidget);
    expect(find.byKey(const Key('map-marker-d1-o1')), findsOneWidget);
    expect(find.byKey(const Key('map-marker-d1-o2')), findsOneWidget);
    expect(find.text('Bộ lọc Place DB & Tạo lại lộ trình:'), findsOneWidget);
  });

  testWidgets(
      'Khám phá tab supports Destination and Place pagination, PlaceType/BudgetTier filters, source_quality_note, and Chưa kiểm chứng badges',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _buildFakeClient();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: client,
          destinationsApiClient: client,
          reviewsApiClient: client,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Khám phá'));
    await tester.pumpAndSettle();

    expect(find.text('Khám phá Destination'), findsOneWidget);
    expect(find.text('Đà Lạt'), findsWidgets);

    // Load more Destinations using hasMore pagination.
    expect(
        find.byKey(const Key('explore-load-more-destinations')), findsOneWidget);
    await tester.ensureVisible(
        find.byKey(const Key('explore-load-more-destinations')));
    await tester.tap(find.byKey(const Key('explore-load-more-destinations')));
    await tester.pumpAndSettle();

    expect(find.text('Hà Nội'), findsWidgets);
    expect(
        find.byKey(const Key('explore-load-more-destinations')), findsNothing);

    // Active Destination (Đà Lạt) shows source_quality_note and page 0 Places.
    expect(
      find.textContaining('Một số Place tại Đà Lạt chưa kiểm chứng.'),
      findsOneWidget,
    );
    expect(find.text('Hồ Xuân Hương'), findsOneWidget);
    expect(find.text('Đã kiểm chứng'), findsWidgets);
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(find.text('Chưa kiểm chứng'), findsWidgets);

    // Load more Places using hasMore pagination.
    await tester
        .ensureVisible(find.byKey(const Key('explore-load-more-places')));
    await tester.tap(find.byKey(const Key('explore-load-more-places')));
    await tester.pumpAndSettle();

    expect(find.text('Tiệm Cà Phê Túi Mơ To'), findsOneWidget);
    expect(find.byKey(const Key('explore-load-more-places')), findsNothing);

    // Filter Places by PlaceType = eating and BudgetTier = saving.
    await tester.ensureVisible(find.byKey(const Key('explore-filter-type-eating')));
    await tester.tap(find.byKey(const Key('explore-filter-type-eating')));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const Key('explore-filter-tier-saving')));
    await tester.tap(find.byKey(const Key('explore-filter-tier-saving')));
    await tester.pumpAndSettle();

    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(find.text('Hồ Xuân Hương'), findsNothing);
    expect(find.text('Tiệm Cà Phê Túi Mơ To'), findsNothing);
    expect(
      client.placeRequests.any(
        (req) =>
            req.destinationId == 'da-lat' &&
            req.placeType == PlaceType.eating &&
            req.budgetTier == BudgetTier.saving,
      ),
      isTrue,
    );

    // Switch to Hà Nội in Khám phá -> loads Hà Nội Places & quality note cleanly.
    await tester
        .ensureVisible(find.byKey(const Key('explore-destination-ha-noi')));
    await tester.tap(find.byKey(const Key('explore-destination-ha-noi')));
    await tester.pumpAndSettle();

    expect(find.text('Phở Gia Truyền Bát Đàn'), findsOneWidget);
    expect(
      find.textContaining('Dữ liệu Review Hà Nội đang là nguồn tham khảo'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Cross-tab coordination: Khám phá jumps to focused Bản đồ Place and Place-filtered Video while preserving Trang chủ state at 375px width',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _buildFakeClient();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: client,
          destinationsApiClient: client,
          reviewsApiClient: client,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Mutate Trang chủ state: choose BudgetMode comfort + Cảnh đẹp and generate Itinerary.
    await tester.tap(find.text('Thoải mái (comfort)'));
    await tester.ensureVisible(find.text('Cảnh đẹp'));
    await tester.tap(find.text('Cảnh đẹp'));
    await tester.ensureVisible(find.text('Tạo Itinerary'));
    await tester.tap(find.text('Tạo Itinerary'));
    await tester.pumpAndSettle();

    expect(find.textContaining('BudgetMode: comfort'), findsOneWidget);
    expect(find.text('Hồ Xuân Hương'), findsOneWidget);

    // 2. Open Khám phá, paginate Places, and jump to Bản đồ for a Place NOT in active Itinerary.
    await tester.tap(find.text('Khám phá'));
    await tester.pumpAndSettle();

    await tester
        .ensureVisible(find.byKey(const Key('explore-load-more-places')));
    await tester.tap(find.byKey(const Key('explore-load-more-places')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
        find.byKey(const Key('explore-place-map-dl-tu-mo-to-cafe')));
    await tester
        .tap(find.byKey(const Key('explore-place-map-dl-tu-mo-to-cafe')));
    await tester.pumpAndSettle();

    // Bản đồ highlights Tiệm Cà Phê Túi Mơ To in Destination Place view and lets Traveler switch to Lộ trình.
    expect(find.text('Bản đồ • Đà Lạt'), findsOneWidget);
    expect(
        find.byKey(const Key('destination-place-inspector')), findsOneWidget);
    expect(find.text('Tiệm Cà Phê Túi Mơ To'), findsOneWidget);
    expect(find.textContaining('75 phút'), findsOneWidget);

    await tester.tap(find.byKey(const Key('map-mode-itinerary')));
    await tester.pumpAndSettle();
    expect(find.byType(ItineraryRouteMap), findsOneWidget);

    // 3. Jump from Khám phá to Bản đồ for a Place INSIDE active Itinerary -> highlights stop in ItineraryRouteMap.
    await tester.tap(find.text('Khám phá'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
        find.byKey(const Key('explore-place-map-dl-banh-mi-xiu-mai-bh')));
    await tester
        .tap(find.byKey(const Key('explore-place-map-dl-banh-mi-xiu-mai-bh')));
    await tester.pumpAndSettle();

    expect(find.byType(ItineraryRouteMap), findsOneWidget);
    expect(
        find.byKey(const Key('itinerary-route-map-inspector')), findsOneWidget);
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(find.textContaining('0.79 km'), findsOneWidget);

    // 4. In Khám phá, paginate to Hà Nội, select it, and open Video filtered to Phở Gia Truyền Bát Đàn.
    await tester.tap(find.text('Khám phá'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
        find.byKey(const Key('explore-load-more-destinations')));
    await tester.tap(find.byKey(const Key('explore-load-more-destinations')));
    await tester.pumpAndSettle();

    await tester
        .ensureVisible(find.byKey(const Key('explore-destination-ha-noi')));
    await tester.tap(find.byKey(const Key('explore-destination-ha-noi')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
        find.byKey(const Key('explore-place-video-hn-pho-bat-dan')));
    await tester
        .tap(find.byKey(const Key('explore-place-video-hn-pho-bat-dan')));
    await tester.pumpAndSettle();

    expect(client.reviewPlaceRequests, contains('hn-pho-bat-dan'));
    expect(find.text('Video Review • Phở Gia Truyền Bát Đàn'), findsOneWidget);
    expect(find.text('Nguồn: @foodtour • TikTok'), findsOneWidget);

    // 5. Return to Trang chủ -> BudgetMode comfort, preferences, and generated Itinerary are preserved.
    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();

    expect(find.textContaining('BudgetMode: comfort'), findsOneWidget);
    expect(find.text('Hồ Xuân Hương'), findsOneWidget);
    final niceViewsChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Cảnh đẹp'),
    );
    expect(niceViewsChip.selected, isTrue);
    expect(client.generateRequests, hasLength(1));

    // Dropdown on Trang chủ reflects Hà Nội selected in Khám phá without losing Trang chủ state.
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .initialValue,
      'ha-noi',
    );
  });

  testWidgets(
      'Bản đồ surfaces explicit network-needed error + retry when DestinationsApiClient fails',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final failingDestinationsClient = _FailingDestinationsClient();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: _buildFakeClient(),
          destinationsApiClient: failingDestinationsClient,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bản đồ'));
    await tester.pumpAndSettle();

    expect(
      find.text('Cần kết nối mạng để tải toạ độ Place'),
      findsOneWidget,
    );
    expect(find.text('Thử lại'), findsOneWidget);
  });
}

class _FailingDestinationsClient implements DestinationsApiClient {
  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    throw Exception('Mất kết nối mạng');
  }

  @override
  Future<PlacesPage> listDestinationPlaces(
    String destinationId, {
    int offset = 0,
    int limit = 20,
    PlaceType? placeType,
    BudgetTier? budgetTier,
  }) async {
    throw Exception('Mất kết nối mạng');
  }
}
