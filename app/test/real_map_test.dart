import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/widgets/tile_map.dart';

/// Fake tile source: no network. Online tiles never finish loading; offline
/// tiles fail like a dropped connection.
class _FakeTileProvider extends TileProvider {
  _FakeTileProvider({required this.offline});

  final bool offline;
  int requests = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    requests += 1;
    return _FakeTileImage(offline);
  }
}

class _FakeTileImage extends ImageProvider<_FakeTileImage> {
  const _FakeTileImage(this.offline);

  final bool offline;

  @override
  Future<_FakeTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _FakeTileImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      offline
          ? Future<ImageInfo>.error(const SocketException('offline'))
          : Completer<ImageInfo>().future,
    );
  }
}

ItineraryItem _stop(int order, String id, String name, double lat, double lng) {
  return ItineraryItem(
    order: order,
    timeSlot: TimeSlot.morning,
    placeId: id,
    name: name,
    placeType: PlaceType.sightseeing,
    budgetTier: BudgetTier.saving,
    lat: lat,
    lng: lng,
    avgDurationMins: 60,
    estCost: 0,
    priceMin: 0,
    priceMax: 0,
    movementEstCost: 0,
    movementMode: MovementMode.none,
  );
}

const _breakdown = CostBreakdown(food: 0, tickets: 0, movement: 0, lodging: 0);

final _itinerary = Itinerary(
  destinationId: 'da-lat',
  destinationName: 'Đà Lạt',
  daysCount: 2,
  budgetMode: BudgetMode.saving,
  preferences: const ['sightseeing'],
  currency: 'VND',
  totalEstCost: 0,
  costBreakdown: _breakdown,
  estCostIsEstimate: true,
  costLabel: 'Chi phí ước tính tham khảo.',
  days: [
    ItineraryDay(
      dayNumber: 1,
      dayEstCost: 0,
      costBreakdown: _breakdown,
      items: [
        _stop(1, 'dl-ho-xuan-huong', 'Hồ Xuân Hương', 11.9416, 108.4419),
        // Two stops at the exact same coordinates must both stay tappable.
        _stop(2, 'dl-cho-dem', 'Chợ Đêm Đà Lạt', 11.9425, 108.4370),
        _stop(
          3,
          'dl-banh-trang-nuong',
          'Bánh Tráng Nướng Dì Đinh',
          11.9425,
          108.4370,
        ),
      ],
    ),
    ItineraryDay(
      dayNumber: 2,
      dayEstCost: 0,
      costBreakdown: _breakdown,
      items: [
        _stop(
          1,
          'dl-thung-lung-tinh-yeu',
          'Thung Lũng Tình Yêu',
          11.9786,
          108.4497,
        ),
        _stop(
          2,
          'dl-tu-mo-to-cafe',
          'Tiệm Cà Phê Túi Mơ To',
          11.9557,
          108.4648,
        ),
      ],
    ),
  ],
);

class _FakeApi implements ItineraryApiClient, DestinationsApiClient {
  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async =>
      _itinerary;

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
          placeCount: 5,
          verifiedReviewCount: 0,
          unverifiedReviewCount: 0,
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
    return PlacesPage(
      destinationId: destinationId,
      offset: offset,
      limit: limit,
      totalCount: 1,
      hasMore: false,
      items: const [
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
          unverifiedReviewCount: 0,
          verificationStatus: ReviewVerificationStatus.unverified,
        ),
      ],
    );
  }
}

Future<void> _pumpApp(WidgetTester tester, MapTileSource tiles) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = _FakeApi();
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: TravelApp(
        apiClient: api,
        destinationsApiClient: api,
        mapTileSource: tiles,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _generateFromMapTab(WidgetTester tester) async {
  await tester.tap(find.text('Bản đồ'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const Key('map-quick-generate-cta')));
  await tester.tap(find.byKey(const Key('map-quick-generate-cta')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(
    find.byKey(const Key('itinerary-route-map-canvas')),
  );
  await tester.pumpAndSettle();
}

Color _markerColor(WidgetTester tester, String markerKey) {
  final container = tester.widget<Container>(
    find
        .descendant(
          of: find.byKey(Key('map-marker-$markerKey')),
          matching: find.byType(Container),
        )
        .first,
  );
  return (container.decoration! as BoxDecoration).color!;
}

const _markerKeys = ['d1-o1', 'd1-o2', 'd1-o3', 'd2-o1', 'd2-o2'];

void main() {
  testWidgets(
    'Bản đồ shows tile basemap with attribution, numbered DayRoute markers per day, all stops fitted',
    (tester) async {
      final tiles = _FakeTileProvider(offline: false);
      await _pumpApp(
        tester,
        MapTileSource(apiKey: 'test-key', tileProvider: tiles),
      );
      await _generateFromMapTab(tester);

      expect(tiles.requests, greaterThan(0));
      expect(
        find.text('© Stadia Maps © OpenMapTiles © OpenStreetMap'),
        findsOneWidget,
      );
      expect(find.text('Cần mạng để xem bản đồ'), findsNothing);

      // Markers numbered by order within each day.
      for (final key in _markerKeys) {
        final order = key.split('-o').last;
        expect(
          find.descendant(
            of: find.byKey(Key('map-marker-$key')),
            matching: find.text(order),
          ),
          findsOneWidget,
        );
      }

      // One colour per DayRoute.
      expect(_markerColor(tester, 'd1-o1'), _markerColor(tester, 'd1-o3'));
      expect(_markerColor(tester, 'd2-o1'), _markerColor(tester, 'd2-o2'));
      expect(
        _markerColor(tester, 'd1-o1'),
        isNot(_markerColor(tester, 'd2-o1')),
      );

      // Auto-fit: every stop is inside the map viewport on open.
      final mapRect = tester.getRect(
        find.byKey(const Key('itinerary-route-map-canvas')),
      );
      for (final key in _markerKeys) {
        expect(
          mapRect.contains(
            tester.getCenter(find.byKey(Key('map-marker-$key'))),
          ),
          isTrue,
          reason: 'marker $key outside map',
        );
      }
    },
  );

  testWidgets(
    'Stops at identical coordinates stay separately visible and tappable',
    (tester) async {
      await _pumpApp(
        tester,
        MapTileSource(
          apiKey: 'test-key',
          tileProvider: _FakeTileProvider(offline: false),
        ),
      );
      await _generateFromMapTab(tester);

      final a = tester.getCenter(find.byKey(const Key('map-marker-d1-o2')));
      final b = tester.getCenter(find.byKey(const Key('map-marker-d1-o3')));
      expect((a - b).distance, greaterThanOrEqualTo(24));

      await tester.tap(find.byKey(const Key('map-marker-d1-o2')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('itinerary-route-map-inspector')),
          matching: find.text('Chợ Đêm Đà Lạt'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('map-marker-d1-o3')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('itinerary-route-map-inspector')),
          matching: find.text('Bánh Tráng Nướng Dì Đinh'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('"Xem trên Bản đồ" centres the map on the selected Place', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      MapTileSource(
        apiKey: 'test-key',
        tileProvider: _FakeTileProvider(offline: false),
      ),
    );
    await _generateFromMapTab(tester);

    // Khám phá and Video share the same focus-on-map path in the shell.
    await tester.tap(find.text('Khám phá'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('explore-place-map-dl-tu-mo-to-cafe')),
    );
    await tester.tap(
      find.byKey(const Key('explore-place-map-dl-tu-mo-to-cafe')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('itinerary-route-map-canvas')),
    );
    await tester.pumpAndSettle();

    final mapCenter = tester.getCenter(
      find.byKey(const Key('itinerary-route-map-canvas')),
    );
    final marker = tester.getCenter(find.byKey(const Key('map-marker-d2-o2')));
    expect((marker - mapCenter).distance, lessThan(4));
  });

  testWidgets(
    'Offline tiles show the network-needed message while the Itinerary list renders',
    (tester) async {
      await _pumpApp(
        tester,
        MapTileSource(
          apiKey: 'test-key',
          tileProvider: _FakeTileProvider(offline: true),
        ),
      );

      await tester.ensureVisible(find.text('Tạo lịch trình'));
      await tester.tap(find.text('Tạo lịch trình'));
      await tester.pumpAndSettle();

      expect(find.text('Cần mạng để xem bản đồ'), findsOneWidget);
      expect(find.text('Thung Lũng Tình Yêu'), findsWidgets);
      expect(find.byKey(const Key('map-marker-d1-o1')), findsOneWidget);
    },
  );

  testWidgets(
    'Without a tile API key the map says it is not configured but markers still work',
    (tester) async {
      final tiles = _FakeTileProvider(offline: false);
      await _pumpApp(tester, MapTileSource(apiKey: '', tileProvider: tiles));
      await _generateFromMapTab(tester);

      expect(find.text('Chưa cấu hình bản đồ'), findsOneWidget);
      expect(tiles.requests, 0);
      await tester.tap(find.byKey(const Key('map-marker-d1-o1')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('itinerary-route-map-inspector')),
        findsOneWidget,
      );
    },
  );
}
