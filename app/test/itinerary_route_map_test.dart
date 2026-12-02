import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/widgets/itinerary_route_map.dart';

class _RecordingApiClient implements ItineraryApiClient {
  _RecordingApiClient(this.response);

  final Itinerary response;
  GenerateItineraryRequest? lastRequest;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    lastRequest = request;
    return response;
  }
}

Itinerary _sampleTwoDayItinerary() {
  return const Itinerary(
    destinationId: 'da-lat',
    destinationName: 'Đà Lạt',
    daysCount: 2,
    budgetMode: BudgetMode.saving,
    preferences: ['good_food', 'nice_views'],
    currency: 'VND',
    totalEstCost: 222000,
    costBreakdown: CostBreakdown(
      food: 95000,
      tickets: 100000,
      movement: 27000,
      lodging: 0,
    ),
    estCostIsEstimate: true,
    costLabel:
        'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.',
    days: [
      ItineraryDay(
        dayNumber: 1,
        dayEstCost: 112000,
        costBreakdown: CostBreakdown(
          food: 95000,
          tickets: 0,
          movement: 17000,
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
          ItineraryItem(
            order: 3,
            timeSlot: TimeSlot.afternoon,
            placeId: 'dl-an-cafe',
            name: 'An Cafe Đà Lạt',
            placeType: PlaceType.cafe,
            budgetTier: BudgetTier.saving,
            lat: 11.9435,
            lng: 108.4366,
            avgDurationMins: 50,
            estCost: 65000,
            priceMin: 35000,
            priceMax: 60000,
            movementEstCost: 5000,
            movementMode: MovementMode.walking,
            distanceFromPrevKm: 0.53,
            clusterId: 0,
          ),
        ],
      ),
      ItineraryDay(
        dayNumber: 2,
        dayEstCost: 110000,
        costBreakdown: CostBreakdown(
          food: 0,
          tickets: 100000,
          movement: 10000,
          lodging: 0,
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
            clusterId: 1,
          ),
          ItineraryItem(
            order: 2,
            timeSlot: TimeSlot.afternoon,
            placeId: 'dl-tu-mo-to-cafe',
            name: 'Tiệm Cà Phê Túi Mơ To',
            placeType: PlaceType.cafe,
            budgetTier: BudgetTier.moderate,
            lat: 11.9557,
            lng: 108.4648,
            avgDurationMins: 75,
            estCost: 0,
            priceMin: 55000,
            priceMax: 85000,
            movementEstCost: 10000,
            movementMode: MovementMode.motorbike,
            distanceFromPrevKm: 1.82,
            clusterId: 1,
          ),
        ],
      ),
    ],
  );
}

void main() {
  test(
      'GenerateItineraryRequest serializes optional PostGIS filters and ItineraryItem parses distance and cluster',
      () {
    const bare = GenerateItineraryRequest(
      destinationId: 'da-lat',
      days: 1,
      budgetMode: BudgetMode.saving,
    );
    expect(bare.toJson(), {
      'destination_id': 'da-lat',
      'days': 1,
      'travelers': 2,
      'budget_mode': 'saving',
      'preferences': <String>[],
    });

    const filtered = GenerateItineraryRequest(
      destinationId: 'da-lat',
      days: 2,
      budgetMode: BudgetMode.comfort,
      preferences: ['good_food'],
      radiusKm: 5.0,
      placeTypes: [PlaceType.eating, PlaceType.cafe],
      budgetTiers: [BudgetTier.moderate, BudgetTier.comfort],
    );
    expect(filtered.toJson(), {
      'destination_id': 'da-lat',
      'days': 2,
      'travelers': 2,
      'budget_mode': 'comfort',
      'preferences': ['good_food'],
      'radius_km': 5.0,
      'place_types': ['eating', 'cafe'],
      'budget_tiers': ['moderate', 'comfort'],
    });

    final itemWithMeta = ItineraryItem.fromJson({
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
      'price_min': 25000,
      'price_max': 40000,
      'movement_est_cost': 12000,
      'movement_mode': 'motorbike',
      'distance_from_prev_km': 0.79,
      'cluster_id': 0,
    });
    expect(itemWithMeta.distanceFromPrevKm, 0.79);
    expect(itemWithMeta.clusterId, 0);
  });

  testWidgets(
      'ItineraryRouteMap shows ordered markers, day selector, and tap-to-inspect DB details',
      (WidgetTester tester) async {
    final itinerary = _sampleTwoDayItinerary();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ItineraryRouteMap(itinerary: itinerary),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byKey(const Key('itinerary-route-map-canvas')), findsOneWidget);
    expect(find.text('Tất cả'), findsOneWidget);
    expect(find.text('Ngày 1 (3 Place)'), findsOneWidget);
    expect(find.text('Ngày 2 (2 Place)'), findsOneWidget);

    // Day 1 initially has markers 1, 2, 3 (and Day 2 adds 1, 2).
    expect(find.byKey(const Key('map-marker-d1-o3')), findsOneWidget);

    // Select Day 2 only -> Day 1 marker 3 disappears, Day 2 markers 1 & 2 remain.
    await tester.tap(find.text('Ngày 2 (2 Place)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map-marker-d1-o3')), findsNothing);
    expect(find.byKey(const Key('map-marker-d2-o1')), findsOneWidget);
    expect(find.byKey(const Key('map-marker-d2-o2')), findsOneWidget);

    // Tap Day 2 marker #2 -> inspector shows grounded DB coordinates, avg_duration_mins, distance, cluster.
    await tester.tap(find.byKey(const Key('map-marker-d2-o2')));
    await tester.pumpAndSettle();

    expect(find.text('Tiệm Cà Phê Túi Mơ To'), findsOneWidget);
    expect(find.textContaining('75 phút'), findsOneWidget);
    expect(find.textContaining('11.9557, 108.4648'), findsOneWidget);
    expect(find.textContaining('1.82 km'), findsOneWidget);
    expect(find.textContaining('Cụm 1'), findsOneWidget);
  });

  testWidgets(
      'ItineraryPlannerScreen embeds ItineraryRouteMap and forwards optional radius, PlaceType, and BudgetTier filters',
      (WidgetTester tester) async {
    final client = _RecordingApiClient(_sampleTwoDayItinerary());

    await tester.pumpWidget(TravelApp(apiClient: client));

    await tester.ensureVisible(find.text('Bộ lọc PostGIS nâng cao (tuỳ chọn)'));
    await tester.tap(find.text('Bộ lọc PostGIS nâng cao (tuỳ chọn)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('5 km'));
    await tester.tap(find.text('5 km'));
    await tester.ensureVisible(find.text('Ăn uống'));
    await tester.tap(find.text('Ăn uống'));
    await tester.ensureVisible(find.text('Tier: moderate'));
    await tester.tap(find.text('Tier: moderate'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tạo Itinerary'));
    await tester.tap(find.text('Tạo Itinerary'));
    await tester.pumpAndSettle();

    expect(client.lastRequest?.radiusKm, 5.0);
    expect(client.lastRequest?.placeTypes, [PlaceType.eating]);
    expect(client.lastRequest?.budgetTiers, [BudgetTier.moderate]);
    expect(find.byType(ItineraryRouteMap), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('map-marker-d1-o2')));
    await tester.tap(find.byKey(const Key('map-marker-d1-o2')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('itinerary-route-map-inspector')),
      findsOneWidget,
    );
    expect(find.textContaining('0.79 km'), findsWidgets);
  });
}
