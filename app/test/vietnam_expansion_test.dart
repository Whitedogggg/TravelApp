import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';

class _FakeItineraryClient implements ItineraryApiClient {
  _FakeItineraryClient({required this.response});

  final Itinerary response;
  GenerateItineraryRequest? lastRequest;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    lastRequest = request;
    return response;
  }
}

class _FakeDestinationsClient implements DestinationsApiClient {
  _FakeDestinationsClient({
    this.page,
    this.pagesByOffset,
    this.placesByOffset,
    this.error,
  });

  final DestinationsPage? page;
  final Map<int, DestinationsPage>? pagesByOffset;
  final Map<int, PlacesPage>? placesByOffset;
  final Object? error;
  final List<(int offset, int limit)> destinationRequests = [];
  final List<(String destId, int offset, int limit)> placeRequests = [];

  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    destinationRequests.add((offset, limit));
    if (error != null) {
      throw error!;
    }
    return pagesByOffset?[offset] ?? page!;
  }

  @override
  Future<PlacesPage> listDestinationPlaces(
    String destinationId, {
    int offset = 0,
    int limit = 20,
    PlaceType? placeType,
    BudgetTier? budgetTier,
  }) async {
    placeRequests.add((destinationId, offset, limit));
    if (error != null) {
      throw error!;
    }
    return placesByOffset?[offset] ??
        PlacesPage(
          destinationId: destinationId,
          offset: offset,
          limit: limit,
          totalCount: 0,
          hasMore: false,
          items: const [],
        );
  }
}

void main() {
  test('DestinationsPage and Itinerary.sourceQualityNote parse Rust JSON contract', () async {
    final mockHttp = MockClient((request) async {
      expect(request.method, 'GET');
      expect(
        request.url.toString(),
        'http://127.0.0.1:3000/api/destinations?offset=0&limit=20',
      );
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'offset': 0,
            'limit': 20,
            'total_count': 2,
            'has_more': false,
            'items': [
              {
                'destination_id': 'da-lat',
                'name': 'Đà Lạt',
                'province': 'Lâm Đồng',
                'place_count': 22,
                'verified_review_count': 0,
                'unverified_review_count': 23,
              },
              {
                'destination_id': 'ha-noi',
                'name': 'Hà Nội',
                'province': 'Hà Nội',
                'place_count': 11,
                'verified_review_count': 0,
                'unverified_review_count': 6,
                'max_days': 2,
              },
            ],
          }),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });

    final client = HttpItineraryApiClient(
      baseUrl: 'http://127.0.0.1:3000',
      httpClient: mockHttp,
    );
    final page = await client.fetchDestinations();
    expect(page.totalCount, 2);
    expect(page.hasMore, isFalse);
    expect(page.items.length, 2);
    expect(page.items[1].destinationId, 'ha-noi');
    expect(page.items[1].name, 'Hà Nội');
    expect(page.items[1].placeCount, 11);
    expect(page.items[1].verifiedReviewCount, 0);
    expect(page.items[1].unverifiedReviewCount, 6);
    expect(page.items[1].maxDays, 2);
    // Older servers without max_days fall back to the request bound.
    expect(page.items[0].maxDays, 14);

    final withNote = Itinerary.fromJson({
      'destination_id': 'ha-noi',
      'destination_name': 'Hà Nội',
      'days_count': 1,
      'budget_mode': 'saving',
      'preferences': const <String>[],
      'currency': 'VND',
      'total_est_cost': 55000,
      'cost_breakdown': const {
        'food': 55000,
        'tickets': 0,
        'movement': 0,
        'lodging': 0,
      },
      'est_cost_is_estimate': true,
      'cost_label': 'Chi phí ước tính tham khảo.',
      'source_quality_note':
          'Lưu ý chất lượng nguồn: Dữ liệu Review hiện tại là nguồn tham khảo chưa kiểm chứng.',
      'days': const [],
    });
    expect(
      withNote.sourceQualityNote,
      'Lưu ý chất lượng nguồn: Dữ liệu Review hiện tại là nguồn tham khảo chưa kiểm chứng.',
    );

    final withoutNote = Itinerary.fromJson({
      'destination_id': 'ha-noi',
      'destination_name': 'Hà Nội',
      'days_count': 1,
      'budget_mode': 'saving',
      'preferences': const <String>[],
      'currency': 'VND',
      'total_est_cost': 55000,
      'cost_breakdown': const {
        'food': 55000,
        'tickets': 0,
        'movement': 0,
        'lodging': 0,
      },
      'est_cost_is_estimate': true,
      'cost_label': 'Chi phí ước tính tham khảo.',
      'days': const [],
    });
    expect(withoutNote.sourceQualityNote, isNull);
  });

  testWidgets(
      'Traveler can choose Vietnam-wide Destinations and sees sourceQualityNote on Itinerary',
      (WidgetTester tester) async {
    final itineraryClient = _FakeItineraryClient(
      response: const Itinerary(
        destinationId: 'ha-noi',
        destinationName: 'Hà Nội',
        daysCount: 1,
        budgetMode: BudgetMode.saving,
        preferences: ['good_food'],
        currency: 'VND',
        totalEstCost: 55000,
        costBreakdown: CostBreakdown(
          food: 55000,
          tickets: 0,
          movement: 0,
          lodging: 0,
        ),
        estCostIsEstimate: true,
        costLabel: 'Chi phí ước tính tham khảo.',
        sourceQualityNote:
            'Lưu ý chất lượng nguồn: Dữ liệu Review chưa kiểm chứng.',
        days: [
          ItineraryDay(
            dayNumber: 1,
            dayEstCost: 55000,
            costBreakdown: CostBreakdown(
              food: 55000,
              tickets: 0,
              movement: 0,
              lodging: 0,
            ),
            items: [
              ItineraryItem(
                order: 1,
                timeSlot: TimeSlot.lunch,
                placeId: 'hn-pho-gia-truyen-bat-dan',
                name: 'Phở Gia Truyền Bát Đàn',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                lat: 21.0333,
                lng: 105.8453,
                avgDurationMins: 40,
                estCost: 55000,
                priceMin: 45000,
                priceMax: 65000,
                movementEstCost: 0,
                movementMode: MovementMode.none,
              ),
            ],
          ),
        ],
      ),
    );

    final destinationsClient = _FakeDestinationsClient(
      page: const DestinationsPage(
        offset: 0,
        limit: 20,
        totalCount: 3,
        hasMore: false,
        items: [
          DestinationSummary(
            destinationId: 'da-lat',
            name: 'Đà Lạt',
            province: 'Lâm Đồng',
            placeCount: 22,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 23,
          ),
          DestinationSummary(
            destinationId: 'ha-noi',
            name: 'Hà Nội',
            province: 'Hà Nội',
            placeCount: 11,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 6,
          ),
          DestinationSummary(
            destinationId: 'ho-chi-minh',
            name: 'TP. Hồ Chí Minh',
            province: 'TP. Hồ Chí Minh',
            placeCount: 11,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 5,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      TravelApp(
        apiClient: itineraryClient,
        destinationsApiClient: destinationsClient,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Hà Nội (11 địa điểm • 0/6 kiểm chứng)').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    expect(itineraryClient.lastRequest?.destinationId, 'ha-noi');
    expect(find.text('Phở Gia Truyền Bát Đàn'), findsOneWidget);
    expect(
      find.text('Lưu ý chất lượng nguồn: Dữ liệu Review chưa kiểm chứng.'),
      findsOneWidget,
    );
  });

  testWidgets('Falls back to default Vietnam Destinations when DestinationsApiClient fails',
      (WidgetTester tester) async {
    final itineraryClient = _FakeItineraryClient(
      response: const Itinerary(
        destinationId: 'da-nang',
        destinationName: 'Đà Nẵng',
        daysCount: 1,
        budgetMode: BudgetMode.saving,
        preferences: ['good_food'],
        currency: 'VND',
        totalEstCost: 45000,
        costBreakdown: CostBreakdown(
          food: 45000,
          tickets: 0,
          movement: 0,
          lodging: 0,
        ),
        estCostIsEstimate: true,
        costLabel: 'Chi phí ước tính tham khảo.',
        days: [],
      ),
    );
    final failingDestinationsClient = _FakeDestinationsClient(
      error: Exception('Offline'),
    );

    await tester.pumpWidget(
      TravelApp(
        apiClient: itineraryClient,
        destinationsApiClient: failingDestinationsClient,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Đà Nẵng (0 địa điểm').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    expect(itineraryClient.lastRequest?.destinationId, 'da-nang');
  });

  test('HttpItineraryApiClient.listDestinationPlaces parses PlacesPage Rust JSON contract', () async {
    final mockHttp = MockClient((request) async {
      expect(request.method, 'GET');
      expect(
        request.url.toString(),
        'http://127.0.0.1:3000/api/destinations/da-lat/places?offset=0&limit=2&place_type=eating&budget_tier=saving',
      );
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'destination_id': 'da-lat',
            'offset': 0,
            'limit': 2,
            'total_count': 3,
            'has_more': true,
            'source_quality_note': 'Lưu ý chất lượng nguồn: Chưa kiểm chứng.',
            'items': [
              {
                'place_id': 'dl-banh-mi-xiu-mai-bh',
                'name': 'Bánh Mì Xíu Mại Bé Linh',
                'place_type': 'eating',
                'budget_tier': 'saving',
                'est_cost': 30000,
                'price_min': 25000,
                'price_max': 40000,
                'avg_duration_mins': 35,
                'lat': 11.9389,
                'lng': 108.4352,
                'verified_review_count': 0,
                'unverified_review_count': 2,
                'verification_status': 'unverified',
              },
            ],
          }),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });

    final client = HttpItineraryApiClient(
      baseUrl: 'http://127.0.0.1:3000',
      httpClient: mockHttp,
    );
    final placesPage = await client.listDestinationPlaces(
      'da-lat',
      offset: 0,
      limit: 2,
      placeType: PlaceType.eating,
      budgetTier: BudgetTier.saving,
    );
    expect(placesPage.destinationId, 'da-lat');
    expect(placesPage.offset, 0);
    expect(placesPage.limit, 2);
    expect(placesPage.totalCount, 3);
    expect(placesPage.hasMore, isTrue);
    expect(placesPage.sourceQualityNote, contains('Chưa kiểm chứng'));
    expect(placesPage.items, hasLength(1));
    expect(placesPage.items.single.name, 'Bánh Mì Xíu Mại Bé Linh');
    expect(placesPage.items.single.placeType, PlaceType.eating);
    expect(placesPage.items.single.budgetTier, BudgetTier.saving);
    expect(
      placesPage.items.single.verificationStatus,
      ReviewVerificationStatus.unverified,
    );
  });

  testWidgets(
      'Traveler can paginate Destinations and inspect paginated indexed Places modal',
      (WidgetTester tester) async {
    final itineraryClient = _FakeItineraryClient(
      response: const Itinerary(
        destinationId: 'da-lat',
        destinationName: 'Đà Lạt',
        daysCount: 1,
        budgetMode: BudgetMode.saving,
        preferences: [],
        currency: 'VND',
        totalEstCost: 0,
        costBreakdown: CostBreakdown(food: 0, tickets: 0, movement: 0, lodging: 0),
        estCostIsEstimate: true,
        costLabel: 'Chi phí ước tính tham khảo.',
        days: [],
      ),
    );

    final destinationsClient = _FakeDestinationsClient(
      pagesByOffset: {
        0: const DestinationsPage(
          offset: 0,
          limit: 1,
          totalCount: 2,
          hasMore: true,
          items: [
            DestinationSummary(
              destinationId: 'da-lat',
              name: 'Đà Lạt',
              province: 'Lâm Đồng',
              placeCount: 22,
              verifiedReviewCount: 1,
              unverifiedReviewCount: 2,
            ),
          ],
        ),
        1: const DestinationsPage(
          offset: 1,
          limit: 1,
          totalCount: 2,
          hasMore: false,
          items: [
            DestinationSummary(
              destinationId: 'ha-noi',
              name: 'Hà Nội',
              province: 'Hà Nội',
              placeCount: 11,
              verifiedReviewCount: 0,
              unverifiedReviewCount: 6,
            ),
          ],
        ),
      },
      placesByOffset: {
        0: const PlacesPage(
          destinationId: 'da-lat',
          offset: 0,
          limit: 1,
          totalCount: 2,
          hasMore: true,
          sourceQualityNote: 'Lưu ý chất lượng nguồn: Một số Place chưa kiểm chứng.',
          items: [
            PlaceSummary(
              placeId: 'dl-1',
              name: 'Bánh Mì Xíu Mại Bé Linh',
              placeType: PlaceType.eating,
              budgetTier: BudgetTier.saving,
              estCost: 30000,
              priceMin: 25000,
              priceMax: 40000,
              avgDurationMins: 35,
              lat: 11.9389,
              lng: 108.4352,
              verifiedReviewCount: 1,
              unverifiedReviewCount: 0,
              verificationStatus: ReviewVerificationStatus.verified,
            ),
          ],
        ),
        1: const PlacesPage(
          destinationId: 'da-lat',
          offset: 1,
          limit: 1,
          totalCount: 2,
          hasMore: false,
          items: [
            PlaceSummary(
              placeId: 'dl-2',
              name: 'Hồ Xuân Hương',
              placeType: PlaceType.sightseeing,
              budgetTier: BudgetTier.saving,
              estCost: 0,
              priceMin: 0,
              priceMax: 0,
              avgDurationMins: 60,
              lat: 11.9416,
              lng: 108.4419,
              verifiedReviewCount: 0,
              unverifiedReviewCount: 1,
              verificationStatus: ReviewVerificationStatus.unverified,
            ),
          ],
        ),
      },
    );

    await tester.pumpWidget(
      TravelApp(
        apiClient: itineraryClient,
        destinationsApiClient: destinationsClient,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tải thêm điểm đến (2)'), findsOneWidget);
    await tester.tap(find.text('Tải thêm điểm đến (2)'));
    await tester.pumpAndSettle();

    expect(destinationsClient.destinationRequests, [(0, 20), (1, 1)]);
    expect(find.text('Tải thêm điểm đến (2)'), findsNothing);

    await tester.tap(find.text('Xem các địa điểm'));
    await tester.pumpAndSettle();

    expect(find.text('Địa điểm • Đà Lạt'), findsOneWidget);
    expect(find.textContaining('Một số Place chưa kiểm chứng.'), findsOneWidget);
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(find.text('Đã kiểm chứng'), findsOneWidget);
    expect(find.text('Tải thêm'), findsOneWidget);

    await tester.tap(find.text('Tải thêm'));
    await tester.pumpAndSettle();

    expect(destinationsClient.placeRequests, [('da-lat', 0, 20), ('da-lat', 1, 1)]);
    expect(find.text('Hồ Xuân Hương'), findsOneWidget);
    expect(find.text('Chưa kiểm chứng'), findsOneWidget);
    expect(find.text('Tải thêm'), findsNothing);
  });

  testWidgets(
      'Day selector is capped at the selected Destination max and explains why',
      (WidgetTester tester) async {
    final itineraryClient = _FakeItineraryClient(
      response: const Itinerary(
        destinationId: 'ha-noi',
        destinationName: 'Hà Nội',
        daysCount: 2,
        budgetMode: BudgetMode.saving,
        preferences: ['good_food'],
        currency: 'VND',
        totalEstCost: 0,
        costBreakdown:
            CostBreakdown(food: 0, tickets: 0, movement: 0, lodging: 0),
        estCostIsEstimate: true,
        costLabel: 'Chi phí ước tính tham khảo.',
        days: [],
      ),
    );
    final destinationsClient = _FakeDestinationsClient(
      page: const DestinationsPage(
        offset: 0,
        limit: 20,
        totalCount: 2,
        hasMore: false,
        items: [
          DestinationSummary(
            destinationId: 'da-lat',
            name: 'Đà Lạt',
            province: 'Lâm Đồng',
            placeCount: 22,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 23,
            maxDays: 4,
          ),
          DestinationSummary(
            destinationId: 'ha-noi',
            name: 'Hà Nội',
            province: 'Hà Nội',
            placeCount: 11,
            verifiedReviewCount: 0,
            unverifiedReviewCount: 6,
            maxDays: 2,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      TravelApp(
        apiClient: itineraryClient,
        destinationsApiClient: destinationsClient,
      ),
    );
    await tester.pumpAndSettle();

    // Đà Lạt allows 4 days: pick the maximum.
    await tester.tap(find.byType(DropdownButton<int>).first);
    await tester.pumpAndSettle();
    expect(find.text('5 ngày'), findsNothing);
    await tester.tap(find.text('4 ngày').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Điểm đến này đủ địa điểm cho tối đa 4 ngày không lặp lại.'),
      findsOneWidget,
    );

    // Switching to Hà Nội (max 2) caps the selection and the request.
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Hà Nội (11 địa điểm').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Điểm đến này đủ địa điểm cho tối đa 2 ngày không lặp lại.'),
      findsOneWidget,
    );
    await tester.tap(find.byType(DropdownButton<int>).first);
    await tester.pumpAndSettle();
    expect(find.text('3 ngày'), findsNothing);
    await tester.tap(find.text('2 ngày').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();
    expect(itineraryClient.lastRequest?.destinationId, 'ha-noi');
    expect(itineraryClient.lastRequest?.days, 2);
  });
}