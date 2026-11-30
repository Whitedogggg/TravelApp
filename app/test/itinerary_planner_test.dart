import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';

class FakeItineraryApiClient implements ItineraryApiClient {
  FakeItineraryApiClient({this.response, this.error});

  final Itinerary? response;
  final Object? error;
  GenerateItineraryRequest? lastRequest;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    lastRequest = request;
    if (error != null) {
      throw error!;
    }
    return response!;
  }
}

void main() {
  test('GenerateItineraryRequest and Itinerary match Rust serde JSON contract', () {
    const request = GenerateItineraryRequest(
      destinationId: 'da-lat',
      days: 2,
      budgetMode: BudgetMode.saving,
      preferences: ['good_food', 'nice_views'],
    );

    expect(request.toJson(), {
      'destination_id': 'da-lat',
      'days': 2,
      'budget_mode': 'saving',
      'preferences': ['good_food', 'nice_views'],
    });

    final parsed = Itinerary.fromJson({
      'destination_id': 'da-lat',
      'destination_name': 'Đà Lạt',
      'days_count': 2,
      'budget_mode': 'saving',
      'preferences': ['good_food'],
      'currency': 'VND',
      'total_est_cost': 410000,
      'est_cost_is_estimate': true,
      'days': [
        {
          'day_number': 1,
          'day_est_cost': 410000,
          'items': [
            {
              'order': 1,
              'time_slot': 'morning',
              'place_id': 'dl-ho-xuan-huong',
              'name': 'Hồ Xuân Hương',
              'place_type': 'sightseeing',
              'budget_tier': 'saving',
              'lat': 11.9416,
              'lng': 108.4419,
              'avg_duration_mins': 60,
              'est_cost': 0,
            },
            {
              'order': 2,
              'time_slot': 'lunch',
              'place_id': 'dl-banh-mi-xiu-mai-bh',
              'name': 'Bánh Mì Xíu Mại Bé Linh',
              'place_type': 'eating',
              'budget_tier': 'saving',
              'lat': 11.9389,
              'lng': 108.4352,
              'avg_duration_mins': 35,
              'est_cost': 30000,
            },
          ],
        },
      ],
    });

    expect(parsed.destinationName, 'Đà Lạt');
    expect(parsed.budgetMode, BudgetMode.saving);
    expect(parsed.totalEstCost, 410000);
    expect(parsed.days.single.items.last.placeId, 'dl-banh-mi-xiu-mai-bh');
    expect(parsed.days.single.items.last.budgetTier, BudgetTier.saving);
  });

  testWidgets('Traveler submits Destination, days, BudgetMode, preferences and views day-by-day Itinerary',
      (WidgetTester tester) async {
    final fakeClient = FakeItineraryApiClient(
      response: const Itinerary(
        destinationId: 'da-lat',
        destinationName: 'Đà Lạt',
        daysCount: 2,
        budgetMode: BudgetMode.comfort,
        preferences: ['nice_views'],
        currency: 'VND',
        totalEstCost: 1970000,
        estCostIsEstimate: true,
        days: [
          ItineraryDay(
            dayNumber: 1,
            dayEstCost: 1745000,
            items: [
              ItineraryItem(
                order: 1,
                timeSlot: 'morning',
                placeId: 'dl-vuon-hoa-thanh-pho',
                name: 'Vườn Hoa Thành Phố Đà Lạt',
                placeType: PlaceType.sightseeing,
                budgetTier: BudgetTier.moderate,
                lat: 11.9506,
                lng: 108.4489,
                avgDurationMins: 90,
                estCost: 100000,
              ),
              ItineraryItem(
                order: 2,
                timeSlot: 'night',
                placeId: 'dl-resort-ho-tuyen-lam',
                name: 'Khu Nghỉ Dưỡng Hồ Tuyền Lâm',
                placeType: PlaceType.lodging,
                budgetTier: BudgetTier.comfort,
                lat: 11.8942,
                lng: 108.4215,
                avgDurationMins: 540,
                estCost: 1645000,
              ),
            ],
          ),
          ItineraryDay(
            dayNumber: 2,
            dayEstCost: 225000,
            items: [
              ItineraryItem(
                order: 1,
                timeSlot: 'morning',
                placeId: 'dl-doi-che-cau-dat',
                name: 'Đồi Chè Cầu Đất',
                placeType: PlaceType.sightseeing,
                budgetTier: BudgetTier.moderate,
                lat: 11.8328,
                lng: 108.5608,
                avgDurationMins: 110,
                estCost: 90000,
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));

    await tester.tap(find.text('Thoải mái (comfort)'));
    await tester.tap(find.text('Cảnh đẹp'));
    await tester.tap(find.text('Tạo Itinerary'));
    await tester.pumpAndSettle();

    expect(fakeClient.lastRequest?.destinationId, 'da-lat');
    expect(fakeClient.lastRequest?.budgetMode, BudgetMode.comfort);
    expect(fakeClient.lastRequest?.preferences, contains('nice_views'));

    expect(find.text('Ngày 1'), findsOneWidget);
    expect(find.text('Ngày 2'), findsOneWidget);
    expect(find.text('Vườn Hoa Thành Phố Đà Lạt'), findsOneWidget);
    expect(find.text('Đồi Chè Cầu Đất'), findsOneWidget);
    expect(find.textContaining('1.970.000 VND'), findsOneWidget);
  });

  testWidgets('Displays error message when generating Itinerary fails',
      (WidgetTester tester) async {
    final fakeClient = FakeItineraryApiClient(
      error: Exception('Backend unavailable'),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));
    await tester.tap(find.text('Tạo Itinerary'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Backend unavailable'), findsOneWidget);
  });

  test('HttpItineraryApiClient posts JSON and parses Itinerary response and errors', () async {
    final mockHttp = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), 'http://127.0.0.1:3000/api/itineraries/generate');
      final decoded = jsonDecode(request.body) as Map<String, dynamic>;
      expect(decoded['destination_id'], 'da-lat');

      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'destination_id': 'da-lat',
            'destination_name': 'Đà Lạt',
            'days_count': 1,
            'budget_mode': 'saving',
            'preferences': <String>[],
            'currency': 'VND',
            'total_est_cost': 30000,
            'est_cost_is_estimate': true,
            'days': [
              {
                'day_number': 1,
                'day_est_cost': 30000,
                'items': [
                  {
                    'order': 1,
                    'time_slot': 'lunch',
                    'place_id': 'dl-banh-mi-xiu-mai-bh',
                    'name': 'Bánh Mì Xíu Mại Bé Linh',
                    'place_type': 'eating',
                    'budget_tier': 'saving',
                    'lat': 11.9389,
                    'lng': 108.4352,
                    'avg_duration_mins': 35,
                    'est_cost': 30000,
                  },
                ],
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
    final itinerary = await client.generateItinerary(
      const GenerateItineraryRequest(
        destinationId: 'da-lat',
        days: 1,
        budgetMode: BudgetMode.saving,
      ),
    );
    expect(itinerary.totalEstCost, 30000);
    expect(itinerary.destinationName, 'Đà Lạt');
    expect(itinerary.days.single.items.single.name, 'Bánh Mì Xíu Mại Bé Linh');

    final failingClient = HttpItineraryApiClient(
      baseUrl: 'http://127.0.0.1:3000',
      httpClient: MockClient((_) async {
        return http.Response(
          jsonEncode({'error': 'not_found', 'message': 'Destination missing'}),
          404,
        );
      }),
    );
    await expectLater(
      failingClient.generateItinerary(
        const GenerateItineraryRequest(
          destinationId: 'missing',
          days: 1,
          budgetMode: BudgetMode.saving,
        ),
      ),
      throwsA(isA<ApiClientException>().having((e) => e.message, 'message', 'Destination missing')),
    );
  });
}
