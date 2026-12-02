import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';

class _ConfigurableItineraryApiClient implements ItineraryApiClient {
  _ConfigurableItineraryApiClient({this.response, this.error});

  Itinerary? response;
  Object? error;
  int generateCalls = 0;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    generateCalls += 1;
    if (error != null) {
      throw error!;
    }
    return response!;
  }
}

Itinerary _buildSampleItinerary({
  BudgetMode budgetMode = BudgetMode.comfort,
  String destinationName = 'Đà Lạt',
}) {
  return Itinerary(
    destinationId: 'da-lat',
    destinationName: destinationName,
    daysCount: 2,
    budgetMode: budgetMode,
    preferences: const ['good_food', 'nice_views'],
    currency: 'VND',
    totalEstCost: 1960000,
    costBreakdown: const CostBreakdown(
      food: 40000,
      tickets: 190000,
      movement: 80000,
      lodging: 1650000,
    ),
    estCostIsEstimate: true,
    costLabel:
        'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.',
    days: const [
      ItineraryDay(
        dayNumber: 1,
        dayEstCost: 1835000,
        costBreakdown: CostBreakdown(
          food: 40000,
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
            distanceFromPrevKm: null,
            clusterId: 1,
            reviewSummary: PlaceReviewSummary(
              summary: 'Vườn hoa rộng rãi, nhiều góc chụp ảnh buổi sáng.',
              chunkCount: 2,
              highlightedFoods: ['Kem bơ cổng vườn'],
              costTips: ['Mua vé tại quầy khoảng 100.000 VND'],
              experienceNotes: ['Nên đi trước 9h để tránh nắng'],
              verificationStatus: ReviewVerificationStatus.verified,
              sources: [
                ReviewSource(
                  sourceUrl: 'https://www.youtube.com/watch?v=dalat-flower-1',
                  attribution: 'Dalat Walk (YouTube)',
                ),
              ],
            ),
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
            estCost: 40000,
            priceMin: 25000,
            priceMax: 45000,
            movementEstCost: 45000,
            movementMode: MovementMode.privateCar,
            distanceFromPrevKm: 2.15,
            clusterId: 1,
            reviewSummary: PlaceReviewSummary(
              summary: 'Xíu mại nóng hổi ăn kèm bánh mì giòn.',
              chunkCount: 1,
              highlightedFoods: ['Bánh mì xíu mại chén'],
              costTips: ['25.000–45.000 VND/phần'],
              experienceNotes: ['Phục vụ nhanh'],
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
            movementMode: MovementMode.motorbike,
            distanceFromPrevKm: 18.4,
            clusterId: 2,
          ),
        ],
      ),
    ],
  );
}

void main() {
  test('Itinerary toJson -> jsonEncode -> fromJson round-trip preserves BudgetMode, costs, Review summaries, and spatial fields', () {
    final original = _buildSampleItinerary();

    final encoded = jsonEncode(original.toJson());
    final decoded = Itinerary.fromJson(jsonDecode(encoded) as Map<String, dynamic>);

    expect(decoded.destinationId, original.destinationId);
    expect(decoded.destinationName, original.destinationName);
    expect(decoded.daysCount, original.daysCount);
    expect(decoded.budgetMode, BudgetMode.comfort);
    expect(decoded.preferences, ['good_food', 'nice_views']);
    expect(decoded.currency, 'VND');
    expect(decoded.totalEstCost, 1960000);
    expect(decoded.costBreakdown.food, 40000);
    expect(decoded.costBreakdown.tickets, 190000);
    expect(decoded.costBreakdown.movement, 80000);
    expect(decoded.costBreakdown.lodging, 1650000);
    expect(decoded.estCostIsEstimate, isTrue);
    expect(decoded.costLabel, original.costLabel);
    expect(decoded.days.length, 2);

    final day1 = decoded.days[0];
    expect(day1.dayNumber, 1);
    expect(day1.dayEstCost, 1835000);
    expect(day1.costBreakdown.lodging, 1650000);
    expect(day1.items.length, 2);

    final lunch = day1.items[1];
    expect(lunch.order, 2);
    expect(lunch.timeSlot, TimeSlot.lunch);
    expect(lunch.placeId, 'dl-banh-mi-xiu-mai-bh');
    expect(lunch.name, 'Bánh Mì Xíu Mại Bé Linh');
    expect(lunch.placeType, PlaceType.eating);
    expect(lunch.budgetTier, BudgetTier.saving);
    expect(lunch.lat, 11.9389);
    expect(lunch.lng, 108.4352);
    expect(lunch.avgDurationMins, 35);
    expect(lunch.estCost, 40000);
    expect(lunch.priceMin, 25000);
    expect(lunch.priceMax, 45000);
    expect(lunch.movementEstCost, 45000);
    expect(lunch.movementMode, MovementMode.privateCar);
    expect(lunch.distanceFromPrevKm, 2.15);
    expect(lunch.clusterId, 1);

    final review = lunch.reviewSummary;
    expect(review, isNotNull);
    expect(review!.summary, 'Xíu mại nóng hổi ăn kèm bánh mì giòn.');
    expect(review.chunkCount, 1);
    expect(review.highlightedFoods, ['Bánh mì xíu mại chén']);
    expect(review.costTips, ['25.000–45.000 VND/phần']);
    expect(review.experienceNotes, ['Phục vụ nhanh']);
    expect(review.verificationStatus, ReviewVerificationStatus.unverified);
    expect(review.sources.single.attribution, '@dalatangi (TikTok)');
    expect(
      review.sources.single.sourceUrl,
      'https://www.tiktok.com/@dalatangi/video/731001',
    );

    final day2Item = decoded.days[1].items.single;
    expect(day2Item.distanceFromPrevKm, 18.4);
    expect(day2Item.clusterId, 2);
    expect(day2Item.reviewSummary, isNull);
  });

  test('SharedPreferencesItinerarySnapshotStore persists, reloads, and deletes immutable snapshots locally', () async {
    SharedPreferences.setMockInitialValues({});
    var tick = 0;
    DateTime nextClock() {
      tick += 1;
      return DateTime.utc(2026, 11, 30, 8, 0, tick);
    }

    final store = SharedPreferencesItinerarySnapshotStore(clock: nextClock);
    expect(await store.listSnapshots(), isEmpty);

    final savingTrip = _buildSampleItinerary(budgetMode: BudgetMode.saving);
    final comfortTrip = _buildSampleItinerary(budgetMode: BudgetMode.comfort);

    final first = await store.saveSnapshot(savingTrip);
    final second = await store.saveSnapshot(comfortTrip);

    expect(first.snapshotId, isNotEmpty);
    expect(second.snapshotId, isNot(first.snapshotId));

    // Reload from a fresh store instance backed by SharedPreferences.
    final reloadedStore = SharedPreferencesItinerarySnapshotStore();
    final listed = await reloadedStore.listSnapshots();
    expect(listed.length, 2);
    // Newest snapshot comes first.
    expect(listed[0].snapshotId, second.snapshotId);
    expect(listed[0].itinerary.budgetMode, BudgetMode.comfort);
    expect(listed[1].snapshotId, first.snapshotId);
    expect(listed[1].itinerary.budgetMode, BudgetMode.saving);
    expect(listed[1].itinerary.totalEstCost, 1960000);
    expect(
      listed[1].itinerary.days.first.items.first.reviewSummary?.summary,
      'Vườn hoa rộng rãi, nhiều góc chụp ảnh buổi sáng.',
    );

    await reloadedStore.deleteSnapshot(second.snapshotId);
    final afterDeleteStore = SharedPreferencesItinerarySnapshotStore();
    final remaining = await afterDeleteStore.listSnapshots();
    expect(remaining.length, 1);
    expect(remaining.single.snapshotId, first.snapshotId);
  });

  testWidgets('Traveler can save a generated Itinerary snapshot locally, inspect it in SavedItinerariesScreen, and delete it', (WidgetTester tester) async {
    final apiClient = _ConfigurableItineraryApiClient(
      response: _buildSampleItinerary(budgetMode: BudgetMode.comfort),
    );
    final store = InMemoryItinerarySnapshotStore(
      clock: () => DateTime.utc(2026, 11, 30, 8, 15),
    );

    await tester.pumpWidget(
      TravelApp(
        apiClient: apiClient,
        snapshotStore: store,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Lưu offline'));
    await tester.tap(find.text('Lưu offline'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Đã lưu lịch trình'), findsOneWidget);
    expect(find.text('(1)'), findsOneWidget);
    expect((await store.listSnapshots()).length, 1);

    await tester.tap(find.text('Đã lưu'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Đà Lạt'), findsWidgets);
    expect(find.textContaining('2 ngày'), findsWidgets);
    expect(find.textContaining('Thoải mái'), findsWidgets);
    expect(find.textContaining('1.960.000 VND'), findsOneWidget);

    await tester.tap(find.byTooltip('Xoá bản lưu'));
    await tester.pumpAndSettle();

    expect(find.text('Chưa có lịch trình nào được lưu offline.'), findsOneWidget);
    expect(await store.listSnapshots(), isEmpty);
  });

  testWidgets('Reopening a saved snapshot offline skips AI/network generation and preserves BudgetMode, costs, Review summaries, and offline-scope notice', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    // Phase 1: online generation + save snapshot into SharedPreferences store.
    final onlineClient = _ConfigurableItineraryApiClient(
      response: _buildSampleItinerary(budgetMode: BudgetMode.comfort),
    );
    final onlineStore = SharedPreferencesItinerarySnapshotStore(
      clock: () => DateTime.utc(2026, 11, 30, 9, 30),
    );

    await tester.pumpWidget(
      TravelApp(
        apiClient: onlineClient,
        snapshotStore: onlineStore,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo lịch trình'));
    await tester.tap(find.text('Tạo lịch trình'));
    await tester.pumpAndSettle();
    expect(onlineClient.generateCalls, 1);

    await tester.ensureVisible(find.text('Lưu offline'));
    await tester.tap(find.text('Lưu offline'));
    await tester.pumpAndSettle();

    // Phase 2: relaunch app offline where ItineraryApiClient throws on generateItinerary.
    final offlineClient = _ConfigurableItineraryApiClient(
      error: Exception('Network offline'),
    );
    final offlineStore = SharedPreferencesItinerarySnapshotStore();

    await tester.pumpWidget(
      TravelApp(
        key: const ValueKey('offline-app-relaunch'),
        apiClient: offlineClient,
        snapshotStore: offlineStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('(1)'), findsOneWidget);
    await tester.tap(find.text('Đã lưu'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mở offline'));
    await tester.pumpAndSettle();

    // Zero AI/network generation calls when reopening saved snapshot.
    expect(offlineClient.generateCalls, 0);
    expect(find.textContaining('Network offline'), findsNothing);

    // Offline scope & no-server-sync notice visible.
    expect(find.textContaining('Đang xem bản lưu offline'), findsOneWidget);
    expect(
      find.textContaining('không gọi AI/tạo lại'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Phạm vi offline chỉ giới hạn trong lịch trình đã lưu'),
      findsOneWidget,
    );
    expect(
      find.textContaining('không đồng bộ máy chủ trong MVP'),
      findsOneWidget,
    );

    // BudgetMode, total + breakdown + per-item costs, and Review summaries retained.
    expect(find.textContaining('Ngân sách: Thoải mái'), findsOneWidget);
    expect(find.textContaining('1.960.000 VND'), findsOneWidget);
    expect(find.textContaining('40.000 VND'), findsWidgets);
    expect(find.textContaining('190.000 VND'), findsOneWidget);
    expect(find.textContaining('80.000 VND'), findsOneWidget);
    expect(find.textContaining('1.650.000 VND'), findsWidgets);
    expect(find.text('Vườn Hoa Thành Phố Đà Lạt'), findsOneWidget);
    expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
    expect(find.text('Đồi Chè Cầu Đất'), findsOneWidget);
    expect(
      find.text('Vườn hoa rộng rãi, nhiều góc chụp ảnh buổi sáng.'),
      findsOneWidget,
    );
    expect(
      find.text('Xíu mại nóng hổi ăn kèm bánh mì giòn.'),
      findsOneWidget,
    );
    expect(find.textContaining('Dalat Walk (YouTube)'), findsOneWidget);
    expect(find.textContaining('@dalatangi (TikTok)'), findsOneWidget);
  });
}
