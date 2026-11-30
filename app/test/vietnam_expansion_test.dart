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
  _FakeDestinationsClient({this.page, this.error});

  final DestinationsPage? page;
  final Object? error;

  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    if (error != null) {
      throw error!;
    }
    return page!;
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
                timeSlot: 'lunch',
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
    await tester.tap(find.text('Hà Nội').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo Itinerary'));
    await tester.tap(find.text('Tạo Itinerary'));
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
    await tester.tap(find.text('Đà Nẵng').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo Itinerary'));
    await tester.tap(find.text('Tạo Itinerary'));
    await tester.pumpAndSettle();

    expect(itineraryClient.lastRequest?.destinationId, 'da-nang');
  });
}
