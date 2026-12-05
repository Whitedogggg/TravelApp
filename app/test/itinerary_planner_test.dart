import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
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
  test('GenerateItineraryRequest and Itinerary match Rust serde JSON contract with cost breakdown', () {
    const request = GenerateItineraryRequest(
      destinationId: 'da-lat',
      days: 2,
      budgetMode: BudgetMode.saving,
      preferences: ['good_food', 'lodging_quality'],
    );

    expect(request.toJson(), {
      'destination_id': 'da-lat',
      'days': 2,
      'travelers': 2,
      'budget_mode': 'saving',
      'preferences': ['good_food', 'lodging_quality'],
    });

    final parsed = Itinerary.fromJson({
      'destination_id': 'da-lat',
      'destination_name': 'Đà Lạt',
      'days_count': 1,
      'budget_mode': 'saving',
      'preferences': ['good_food', 'lodging_quality'],
      'currency': 'VND',
      'total_est_cost': 42000,
      'cost_breakdown': {
        'food': 30000,
        'tickets': 0,
        'movement': 12000,
        'lodging': 0,
      },
      'est_cost_is_estimate': true,
      'cost_label':
          'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.',
      'days': [
        {
          'day_number': 1,
          'day_est_cost': 42000,
          'cost_breakdown': {
            'food': 30000,
            'tickets': 0,
            'movement': 12000,
            'lodging': 0,
          },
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
              'price_min': 0,
              'price_max': 0,
              'movement_est_cost': 0,
              'movement_mode': 'none',
            },
            {
              'order': 2,
              'time_slot': 'lunch',
              'place_id': 'dl-banh-mi-xiu-mai-bh',
              'name': 'Bánh Mì Xíu Mại Bé Linh',
              'place_type': 'eating',
              'budget_tier': 'moderate',
              'lat': 11.9389,
              'lng': 108.4352,
              'avg_duration_mins': 35,
              'est_cost': 30000,
              'price_min': 25000,
              'price_max': 40000,
              'movement_est_cost': 12000,
              'movement_mode': 'motorbike',
              'review_summary': {
                'summary': 'Chén xíu mại nóng hổi ăn kèm bánh mì giòn.',
                'chunk_count': 2,
                'highlighted_foods': ['Bánh mì xíu mại chén'],
                'cost_tips': ['Khoảng 25.000–35.000 VND/phần'],
                'experience_notes': ['Quán bình dân lên món nhanh'],
                'verification_status': 'verified',
                'sources': [
                  {
                    'source_url': 'https://www.tiktok.com/@dalatangi/video/731001',
                    'attribution': '@dalatangi (TikTok)',
                  },
                ],
              },
            },
          ],
        },
      ],
    });

    expect(parsed.destinationName, 'Đà Lạt');
    expect(parsed.budgetMode, BudgetMode.saving);
    expect(parsed.totalEstCost, 42000);
    expect(parsed.costBreakdown.food, 30000);
    expect(parsed.costBreakdown.movement, 12000);
    expect(parsed.costLabel, contains('không phải giá cam kết'));
    expect(parsed.days.single.items.last.budgetTier, BudgetTier.moderate);
    expect(parsed.days.single.items.last.priceMin, 25000);
    expect(parsed.days.single.items.last.priceMax, 40000);
    expect(parsed.days.single.items.last.movementEstCost, 12000);
    expect(parsed.days.single.items.first.reviewSummary, isNull);
    final lunchReview = parsed.days.single.items.last.reviewSummary;
    expect(lunchReview, isNotNull);
    expect(lunchReview!.chunkCount, 2);
    expect(lunchReview.highlightedFoods, ['Bánh mì xíu mại chén']);
    expect(lunchReview.costTips, ['Khoảng 25.000–35.000 VND/phần']);
    expect(lunchReview.experienceNotes, ['Quán bình dân lên món nhanh']);
    expect(lunchReview.verificationStatus, ReviewVerificationStatus.verified);
    expect(lunchReview.sources.single.attribution, '@dalatangi (TikTok)');
    expect(
      lunchReview.sources.single.sourceUrl,
      'https://www.tiktok.com/@dalatangi/video/731001',
    );
  });

  testWidgets(
      'Traveler controls BudgetMode and separate preferences, and sees breakdown, BudgetTier, and estimate disclaimer',
      (WidgetTester tester) async {
    final fakeClient = FakeItineraryApiClient(
      response: const Itinerary(
        destinationId: 'da-lat',
        destinationName: 'Đà Lạt',
        daysCount: 2,
        budgetMode: BudgetMode.comfort,
        preferences: ['nice_views', 'lodging_quality'],
        currency: 'VND',
        totalEstCost: 1920000,
        costBreakdown: CostBreakdown(
          food: 0,
          tickets: 190000,
          movement: 80000,
          lodging: 1650000,
        ),
        estCostIsEstimate: true,
        costLabel:
            'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.',
        days: [
          ItineraryDay(
            dayNumber: 1,
            dayEstCost: 1795000,
            costBreakdown: CostBreakdown(
              food: 0,
              tickets: 100000,
              movement: 45000,
              lodging: 1650000,
            ),
            items: [
              ItineraryItem(
                order: 1,
                timeSlot: TimeSlot.morning,
                placeId: 'dl-vuon-hoa-thanh-pho',
                name: 'Vườn Hoa Thành Phố Đà Lạt',
                placeType: PlaceType.sightseeing,
                budgetTier: BudgetTier.moderate,
                lat: 11.9506,
                lng: 108.4489,
                avgDurationMins: 90,
                estCost: 100000,
                priceMin: 100000,
                priceMax: 120000,
                movementEstCost: 0,
                movementMode: MovementMode.none,
              ),
              ItineraryItem(
                order: 2,
                timeSlot: TimeSlot.night,
                placeId: 'dl-resort-ho-tuyen-lam',
                name: 'Khu Nghỉ Dưỡng Hồ Tuyền Lâm',
                placeType: PlaceType.lodging,
                budgetTier: BudgetTier.comfort,
                lat: 11.8942,
                lng: 108.4215,
                avgDurationMins: 540,
                estCost: 1650000,
                priceMin: 1400000,
                priceMax: 2200000,
                movementEstCost: 45000,
                movementMode: MovementMode.privateCar,
              ),
            ],
          ),
          ItineraryDay(
            dayNumber: 2,
            dayEstCost: 125000,
            costBreakdown: CostBreakdown(
              food: 0,
              tickets: 90000,
              movement: 35000,
              lodging: 0,
            ),
            items: [
              ItineraryItem(
                order: 1,
                timeSlot: TimeSlot.morning,
                placeId: 'dl-doi-che-cau-dat',
                name: 'Đồi Chè Cầu Đất',
                placeType: PlaceType.sightseeing,
                budgetTier: BudgetTier.moderate,
                lat: 11.8328,
                lng: 108.5608,
                avgDurationMins: 110,
                estCost: 90000,
                priceMin: 70000,
                priceMax: 120000,
                movementEstCost: 35000,
                movementMode: MovementMode.privateCar,
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));

    await tester.tap(find.text('Thoải mái'));
    await tester.tap(find.text('Cảnh đẹp'));
    await tester.ensureVisible(find.text('Lưu trú chất lượng'));
    await tester.tap(find.text('Lưu trú chất lượng'));
    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    expect(fakeClient.lastRequest?.destinationId, 'da-lat');
    expect(fakeClient.lastRequest?.budgetMode, BudgetMode.comfort);
    expect(
      fakeClient.lastRequest?.preferences,
      containsAll(['nice_views', 'lodging_quality']),
    );

    expect(find.text('Ngày 1'), findsOneWidget);
    expect(find.text('Ngày 2'), findsOneWidget);
    expect(find.text('Vườn Hoa Thành Phố Đà Lạt'), findsOneWidget);
    expect(find.text('Đồi Chè Cầu Đất'), findsOneWidget);
    expect(find.textContaining('1.920.000 VND'), findsOneWidget);
    expect(find.textContaining('190.000 VND'), findsOneWidget);
    expect(find.textContaining('80.000 VND'), findsOneWidget);
    expect(find.textContaining('1.650.000 VND'), findsWidgets);
    expect(find.textContaining('Mức giá: Vừa'), findsWidgets);
    expect(find.textContaining('Mức giá: Cao'), findsOneWidget);
    expect(find.textContaining('không phải giá cam kết'), findsOneWidget);
  });

  testWidgets(
      'Displays Review summary, food/cost/experience highlights, source attribution, unverified marker, and honest empty state',
      (WidgetTester tester) async {
    final fakeClient = FakeItineraryApiClient(
      response: const Itinerary(
        destinationId: 'da-lat',
        destinationName: 'Đà Lạt',
        daysCount: 1,
        budgetMode: BudgetMode.saving,
        preferences: ['good_food'],
        currency: 'VND',
        totalEstCost: 70000,
        costBreakdown: CostBreakdown(
          food: 70000,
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
            dayEstCost: 70000,
            costBreakdown: CostBreakdown(
              food: 70000,
              tickets: 0,
              movement: 0,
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
                movementEstCost: 0,
                movementMode: MovementMode.none,
                reviewSummary: PlaceReviewSummary(
                  summary: 'Chén xíu mại nóng hổi ăn kèm bánh mì giòn.',
                  chunkCount: 2,
                  highlightedFoods: ['Bánh mì xíu mại chén'],
                  costTips: ['Đi trước 8h sáng, giá 25.000–35.000 VND'],
                  experienceNotes: ['Ngồi vỉa hè ấm cúng'],
                  verificationStatus: ReviewVerificationStatus.verified,
                  sources: [
                    ReviewSource(
                      sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
                      attribution: '@dalatangi (TikTok)',
                    ),
                  ],
                ),
              ),
              ItineraryItem(
                order: 3,
                timeSlot: TimeSlot.evening,
                placeId: 'dl-quan-moi',
                name: 'Quán Mới Mở',
                placeType: PlaceType.eating,
                budgetTier: BudgetTier.saving,
                lat: 11.9400,
                lng: 108.4400,
                avgDurationMins: 40,
                estCost: 40000,
                priceMin: 40000,
                priceMax: 40000,
                movementEstCost: 0,
                movementMode: MovementMode.none,
                isSample: true,
                reviewSummary: PlaceReviewSummary(
                  summary: 'Quán mới mở gần hồ.',
                  chunkCount: 1,
                  highlightedFoods: [],
                  costTips: [],
                  experienceNotes: ['Chưa rõ giờ mở cửa'],
                  verificationStatus: ReviewVerificationStatus.unverified,
                  sources: [
                    ReviewSource(
                      sourceUrl: 'https://example.com/du-lieu-mau/rev-guest',
                      attribution: '@du_lieu_mau (Dữ liệu mẫu)',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));
    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    expect(find.text('Chưa có Review từ nguồn cho địa điểm này.'), findsOneWidget);
    expect(find.text('Chén xíu mại nóng hổi ăn kèm bánh mì giòn.'), findsOneWidget);
    expect(find.textContaining('Tóm tắt Review'), findsWidgets);
    expect(find.textContaining('Món nổi bật: Bánh mì xíu mại chén'), findsOneWidget);
    expect(
      find.textContaining('Tip chi phí: Đi trước 8h sáng, giá 25.000–35.000 VND'),
      findsOneWidget,
    );
    expect(find.textContaining('Trải nghiệm: Ngồi vỉa hè ấm cúng'), findsOneWidget);
    expect(find.textContaining('@dalatangi (TikTok)'), findsOneWidget);
    expect(
      find.textContaining('https://www.tiktok.com/@dalatangi/video/731001'),
      findsOneWidget,
    );
    expect(find.text('Chưa kiểm chứng'), findsOneWidget);
    // Sample stop: labelled, and its fake source link is not offered.
    expect(find.text('Dữ liệu mẫu'), findsOneWidget);
    expect(find.textContaining('example.com/du-lieu-mau'), findsNothing);

    await tester.ensureVisible(
      find.textContaining('https://www.tiktok.com/@dalatangi/video/731001'),
    );
    await tester.tap(
      find.textContaining('https://www.tiktok.com/@dalatangi/video/731001'),
    );
    await tester.pump();
    expect(
      find.text('Đã sao chép link nguồn: https://www.tiktok.com/@dalatangi/video/731001'),
      findsOneWidget,
    );
  });

  testWidgets('Displays error message when generating Itinerary fails',
      (WidgetTester tester) async {
    final fakeClient = FakeItineraryApiClient(
      error: Exception('Backend unavailable'),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));
    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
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
            'cost_breakdown': {
              'food': 30000,
              'tickets': 0,
              'movement': 0,
              'lodging': 0,
            },
            'est_cost_is_estimate': true,
            'cost_label':
                'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.',
            'days': [
              {
                'day_number': 1,
                'day_est_cost': 30000,
                'cost_breakdown': {
                  'food': 30000,
                  'tickets': 0,
                  'movement': 0,
                  'lodging': 0,
                },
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
                    'price_min': 25000,
                    'price_max': 40000,
                    'movement_est_cost': 0,
                    'movement_mode': 'none',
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

  testWidgets('Shows loading skeleton and honest indexed-data copy while generating Itinerary',
      (WidgetTester tester) async {
    final completer = Completer<Itinerary>();
    final pendingClient = _CompleterApiClient(completer.future);

    await tester.pumpWidget(TravelApp(apiClient: pendingClient));
    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pump();

    expect(
      find.text('Đang lập lịch trình từ địa điểm và Review đã thu thập...'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('itinerary-loading-skeleton')), findsOneWidget);

    completer.complete(
      const Itinerary(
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
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('itinerary-loading-skeleton')), findsNothing);
  });

  testWidgets(
      'Traveler sets number of travelers; request carries it and totals read "cho N người" with disclaimer',
      (WidgetTester tester) async {
    final fakeClient = FakeItineraryApiClient(
      response: const Itinerary(
        destinationId: 'da-lat',
        destinationName: 'Đà Lạt',
        daysCount: 1,
        travelers: 3,
        budgetMode: BudgetMode.saving,
        preferences: [],
        currency: 'VND',
        totalEstCost: 300000,
        costBreakdown:
            CostBreakdown(food: 300000, tickets: 0, movement: 0, lodging: 0),
        estCostIsEstimate: true,
        costLabel:
            'Chi phí ước tính tham khảo, không phải giá cam kết. Tổng cho 3 người.',
        days: [],
      ),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));
    await tester.ensureVisible(find.text('2 người'));
    await tester.tap(find.text('2 người'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 người').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    expect(fakeClient.lastRequest?.travelers, 3);
    expect(fakeClient.lastRequest?.toJson()['travelers'], 3);
    expect(
      find.textContaining('Tổng dự kiến cho 3 người: 300.000 VND'),
      findsOneWidget,
    );
    expect(find.textContaining('không phải giá cam kết'), findsOneWidget);
  });

  test(
      'Itinerary snapshot JSON round-trip keeps travelers; legacy snapshots default to 2',
      () {
    const itinerary = Itinerary(
      destinationId: 'da-lat',
      destinationName: 'Đà Lạt',
      daysCount: 1,
      travelers: 5,
      budgetMode: BudgetMode.saving,
      preferences: [],
      currency: 'VND',
      totalEstCost: 0,
      costBreakdown: CostBreakdown(food: 0, tickets: 0, movement: 0, lodging: 0),
      estCostIsEstimate: true,
      costLabel: 'Chi phí ước tính tham khảo.',
      days: [],
    );
    final json =
        jsonDecode(jsonEncode(itinerary.toJson())) as Map<String, dynamic>;
    expect(json['travelers'], 5);
    expect(Itinerary.fromJson(json).travelers, 5);
    expect(Itinerary.fromJson(json..remove('travelers')).travelers, 2);
  });

  testWidgets('Traveler sees a concrete start time for every stop',
      (WidgetTester tester) async {
    Map<String, dynamic> stop(int order, String slot, String start, String name) => {
          'order': order,
          'time_slot': slot,
          'start_time': start,
          'place_id': 'dl-$order',
          'name': name,
          'place_type': slot == 'lunch' ? 'eating' : 'sightseeing',
          'budget_tier': 'saving',
          'lat': 11.94,
          'lng': 108.44,
          'avg_duration_mins': 60,
          'est_cost': 0,
          'price_min': 0,
          'price_max': 0,
          'movement_est_cost': 0,
          'movement_mode': 'none',
        };
    final fakeClient = FakeItineraryApiClient(
      response: Itinerary.fromJson({
        'destination_id': 'da-lat',
        'destination_name': 'Đà Lạt',
        'days_count': 1,
        'budget_mode': 'saving',
        'preferences': <String>[],
        'currency': 'VND',
        'total_est_cost': 0,
        'cost_breakdown': {'food': 0, 'tickets': 0, 'movement': 0, 'lodging': 0},
        'est_cost_is_estimate': true,
        'cost_label': 'Chi phí ước tính tham khảo.',
        'days': [
          {
            'day_number': 1,
            'day_est_cost': 0,
            'cost_breakdown': {'food': 0, 'tickets': 0, 'movement': 0, 'lodging': 0},
            'items': [
              stop(1, 'morning', '08:06', 'Hồ Xuân Hương'),
              stop(2, 'lunch', '11:30', 'Quán Trưa'),
            ],
          },
        ],
      }),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));
    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    expect(find.text('Bắt đầu lúc 08:06'), findsOneWidget);
    expect(find.text('Bắt đầu lúc 11:30'), findsOneWidget);
  });

  testWidgets(
      'Unknown price and estimated duration are shown honestly, with a note on start times',
      (WidgetTester tester) async {
    final fakeClient = FakeItineraryApiClient(
      response: Itinerary.fromJson({
        'destination_id': 'da-lat',
        'destination_name': 'Đà Lạt',
        'days_count': 1,
        'budget_mode': 'saving',
        'preferences': <String>[],
        'currency': 'VND',
        'total_est_cost': 0,
        'cost_breakdown': {'food': 0, 'tickets': 0, 'movement': 0, 'lodging': 0},
        'est_cost_is_estimate': true,
        'cost_label': 'Chi phí ước tính tham khảo. Chưa gồm 1 địa điểm chưa rõ giá.',
        'days': [
          {
            'day_number': 1,
            'day_est_cost': 0,
            'cost_breakdown': {'food': 0, 'tickets': 0, 'movement': 0, 'lodging': 0},
            'items': [
              {
                'order': 1,
                'time_slot': 'morning',
                'start_time': '08:00',
                'place_id': 'osm-quan',
                'name': 'Quán OSM',
                'place_type': 'eating',
                // Ingestion default tier for an unknown price: never shown as fact.
                'budget_tier': 'moderate',
                'lat': 11.94,
                'lng': 108.44,
                'avg_duration_mins': 45,
                'duration_is_estimate': true,
                'movement_est_cost': 0,
                'movement_mode': 'none',
              },
            ],
          },
        ],
      }),
    );

    await tester.pumpWidget(TravelApp(apiClient: fakeClient));
    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Chưa rõ giá'), findsWidgets);
    expect(find.textContaining('Mức giá: Vừa'), findsNothing);
    expect(find.textContaining('khoảng 45 phút (ước tính chung)'), findsOneWidget);
    expect(find.textContaining('Chưa gồm 1 địa điểm chưa rõ giá'), findsOneWidget);
    expect(find.textContaining('thời lượng ước tính chung'), findsOneWidget);
  });
}

class _CompleterApiClient implements ItineraryApiClient {
  const _CompleterApiClient(this.future);
  final Future<Itinerary> future;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) => future;
}
