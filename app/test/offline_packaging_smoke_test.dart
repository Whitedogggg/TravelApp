import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/widgets/itinerary_route_map.dart';
import 'package:travelapp/widgets/liquid_glass_bottom_bar.dart';
import 'package:travelapp/widgets/review_video_feed.dart';

class _OfflineFailingApiClient
    implements
        ItineraryApiClient,
        DestinationsApiClient,
        PlaceReviewsApiClient {
  _OfflineFailingApiClient({
    this.itineraryResponse,
    this.offlineError,
  });

  final Itinerary? itineraryResponse;
  final Object? offlineError;

  int generateCalls = 0;
  int destinationsCalls = 0;
  int reviewsCalls = 0;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    generateCalls += 1;
    if (offlineError != null) {
      throw offlineError!;
    }
    return itineraryResponse!;
  }

  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    destinationsCalls += 1;
    if (offlineError != null) {
      throw offlineError!;
    }
    return const DestinationsPage(
      offset: 0,
      limit: 20,
      totalCount: 1,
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
    throw offlineError ??
        const ApiClientException('Mất kết nối mạng (offline)');
  }

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(
    String placeId, {
    int offset = 0,
    int limit = 5,
  }) async {
    reviewsCalls += 1;
    throw offlineError ??
        const ApiClientException('Mất kết nối mạng (offline)');
  }

  @override
  Future<DestinationReviewsPage> fetchDestinationReviews(
    String destinationId, {
    int offset = 0,
    int limit = 5,
  }) async {
    reviewsCalls += 1;
    throw offlineError ??
        const ApiClientException('Mất kết nối mạng (offline)');
  }
}

Itinerary _buildHanoiSavingItinerary() {
  return const Itinerary(
    destinationId: 'ha-noi',
    destinationName: 'Hà Nội',
    daysCount: 2,
    budgetMode: BudgetMode.saving,
    preferences: ['good_food', 'less_travel'],
    currency: 'VND',
    totalEstCost: 455000,
    costBreakdown: CostBreakdown(
      food: 105000,
      tickets: 50000,
      movement: 20000,
      lodging: 280000,
    ),
    estCostIsEstimate: true,
    costLabel:
        'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển theo khoảng cách), không phải giá cam kết.',
    sourceQualityNote:
        'Lưu ý chất lượng nguồn: Dữ liệu Review hiện tại là nguồn tham khảo chưa kiểm chứng.',
    days: [
      ItineraryDay(
        dayNumber: 1,
        dayEstCost: 395000,
        costBreakdown: CostBreakdown(
          food: 55000,
          tickets: 50000,
          movement: 10000,
          lodging: 280000,
        ),
        items: [
          ItineraryItem(
            order: 1,
            timeSlot: TimeSlot.morning,
            placeId: 'hn-ho-hoan-kiem',
            name: 'Hồ Hoàn Kiếm',
            placeType: PlaceType.sightseeing,
            budgetTier: BudgetTier.saving,
            lat: 21.0288,
            lng: 105.8525,
            avgDurationMins: 60,
            estCost: 0,
            priceMin: 0,
            priceMax: 0,
            movementEstCost: 0,
            movementMode: MovementMode.none,
            clusterId: 1,
            reviewSummary: PlaceReviewSummary(
              summary: 'Đi bộ buổi sáng quanh hồ thoáng mát, miễn phí vé.',
              chunkCount: 1,
              highlightedFoods: ['Trà đá vỉa hè'],
              costTips: ['Tham quan quanh hồ miễn phí'],
              experienceNotes: ['Nên đi trước 8h sáng'],
              verificationStatus: ReviewVerificationStatus.verified,
              sources: [
                ReviewSource(
                  sourceUrl: 'https://www.tiktok.com/@hanoiwander/video/101',
                  attribution: '@hanoiwander (TikTok)',
                ),
              ],
            ),
          ),
          ItineraryItem(
            order: 2,
            timeSlot: TimeSlot.lunch,
            placeId: 'hn-pho-bat-dan',
            name: 'Phở Gia Truyền Bát Đàn',
            placeType: PlaceType.eating,
            budgetTier: BudgetTier.saving,
            lat: 21.0334,
            lng: 105.8458,
            avgDurationMins: 40,
            estCost: 55000,
            priceMin: 50000,
            priceMax: 65000,
            movementEstCost: 10000,
            movementMode: MovementMode.motorbike,
            distanceFromPrevKm: 0.85,
            clusterId: 1,
            reviewSummary: PlaceReviewSummary(
              summary: 'Nước dùng thanh, thịt bò mềm, nên xếp hàng sớm.',
              chunkCount: 1,
              highlightedFoods: ['Phở tái nạm'],
              costTips: ['50.000–65.000 VND/bát'],
              experienceNotes: ['Đông khách tầm 8h–10h'],
              verificationStatus: ReviewVerificationStatus.unverified,
              sources: [
                ReviewSource(
                  sourceUrl: 'https://www.youtube.com/watch?v=hn-pho-1',
                  attribution: 'Hanoi Food Walk (YouTube)',
                ),
              ],
            ),
          ),
        ],
      ),
      ItineraryDay(
        dayNumber: 2,
        dayEstCost: 60000,
        costBreakdown: CostBreakdown(
          food: 50000,
          tickets: 0,
          movement: 10000,
          lodging: 0,
        ),
        items: [
          ItineraryItem(
            order: 1,
            timeSlot: TimeSlot.morning,
            placeId: 'hn-cafe-giang',
            name: 'Cà Phê Giảng',
            placeType: PlaceType.cafe,
            budgetTier: BudgetTier.saving,
            lat: 21.0355,
            lng: 105.8539,
            avgDurationMins: 45,
            estCost: 50000,
            priceMin: 35000,
            priceMax: 55000,
            movementEstCost: 10000,
            movementMode: MovementMode.walking,
            distanceFromPrevKm: 0.9,
            clusterId: 1,
          ),
        ],
      ),
    ],
  );
}

void main() {
  test(
    'Android and iOS packaging configs share TravelApp identity, network support, and zero auth permissions',
    () {
      final mainManifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final debugManifest =
          File('android/app/src/debug/AndroidManifest.xml').readAsStringSync();
      final gradleBuild = File('android/app/build.gradle.kts').readAsStringSync();
      final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
      final pbxproj =
          File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();

      // Android release/main manifest must include INTERNET permission & TravelApp label.
      expect(
        mainManifest,
        contains('android.permission.INTERNET'),
        reason: 'Release APK/AAB requires INTERNET permission in main AndroidManifest.xml',
      );
      expect(mainManifest, contains('android:label="TravelApp"'));
      expect(debugManifest, contains('android:usesCleartextTraffic="true"'));
      expect(gradleBuild, contains('applicationId = "com.travelapp.travelapp"'));
      expect(gradleBuild, contains('namespace = "com.travelapp.travelapp"'));

      // iOS Info.plist & Xcode project must match TravelApp identity & local dev ATS.
      expect(infoPlist, contains('<string>TravelApp</string>'));
      expect(infoPlist, contains('<key>NSAllowsLocalNetworking</key>'));
      expect(pbxproj, contains('PRODUCT_BUNDLE_IDENTIFIER = com.travelapp.travelapp;'));

      // Neither platform requests auth, biometrics, contacts, or tracking permissions.
      expect(mainManifest, isNot(contains('USE_BIOMETRIC')));
      expect(mainManifest, isNot(contains('USE_FINGERPRINT')));
      expect(infoPlist, isNot(contains('NSFaceIDUsageDescription')));
      expect(infoPlist, isNot(contains('NSUserTrackingUsageDescription')));
    },
  );

  testWidgets(
    'Saved ha-noi Itinerary reopens offline cleanly when all network API clients fail, with zero generate calls',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      final onlineClient = _OfflineFailingApiClient(
        itineraryResponse: _buildHanoiSavingItinerary(),
      );
      final onlineStore = SharedPreferencesItinerarySnapshotStore(
        clock: () => DateTime.utc(2026, 11, 30, 10, 0),
      );

      await tester.pumpWidget(
        TravelApp(
          apiClient: onlineClient,
          destinationsApiClient: onlineClient,
          reviewsApiClient: onlineClient,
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

      // Relaunch offline: all three network API clients throw offline errors.
      final offlineClient = _OfflineFailingApiClient(
        offlineError: const ApiClientException('Mất kết nối mạng (offline)'),
      );
      final offlineStore = SharedPreferencesItinerarySnapshotStore();

      await tester.pumpWidget(
        TravelApp(
          key: const ValueKey('offline-hanoi-relaunch'),
          apiClient: offlineClient,
          destinationsApiClient: offlineClient,
          reviewsApiClient: offlineClient,
          snapshotStore: offlineStore,
        ),
      );
      await tester.pumpAndSettle();

      // DestinationsApiClient failed in initState, yet planner keeps offline fallback list cleanly.
      expect(offlineClient.destinationsCalls, 1);
      expect(find.textContaining('Đà Lạt (0 địa điểm'), findsOneWidget);
      expect(find.text('(1)'), findsOneWidget);

      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mở offline'));
      await tester.pumpAndSettle();

      // Zero generate/reviews API calls made when reopening saved snapshot offline.
      expect(offlineClient.generateCalls, 0);
      expect(offlineClient.reviewsCalls, 0);

      // Verify saved Hà Nội Itinerary, BudgetMode, CostBreakdown, estCost, Review summaries, and route map.
      expect(find.text('Hà Nội • 2 ngày'), findsOneWidget);
      expect(find.textContaining('Ngân sách: Tiết kiệm'), findsOneWidget);
      expect(find.textContaining('455.000 VND'), findsOneWidget);
      expect(find.textContaining('105.000 VND'), findsOneWidget);
      expect(find.textContaining('50.000 VND'), findsWidgets);
      expect(find.textContaining('20.000 VND'), findsOneWidget);
      expect(find.textContaining('280.000 VND'), findsWidgets);
      expect(find.text('Hồ Hoàn Kiếm'), findsOneWidget);
      expect(find.text('Phở Gia Truyền Bát Đàn'), findsOneWidget);
      expect(find.text('Cà Phê Giảng'), findsOneWidget);
      expect(
        find.text('Nước dùng thanh, thịt bò mềm, nên xếp hàng sớm.'),
        findsOneWidget,
      );
      expect(find.textContaining('@hanoiwander (TikTok)'), findsOneWidget);
      expect(find.textContaining('Hanoi Food Walk (YouTube)'), findsOneWidget);

      // Ordered route map renders offline DB coordinates + day markers.
      expect(find.byType(ItineraryRouteMap), findsOneWidget);
      expect(
        find.byKey(const ValueKey('itinerary-route-map-canvas')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('map-marker-d1-o1')), findsOneWidget);
      expect(find.byKey(const ValueKey('map-marker-d1-o2')), findsOneWidget);
      expect(find.byKey(const ValueKey('map-marker-d2-o1')), findsOneWidget);
    },
  );

  testWidgets(
    'Tapping Xem Video Review from a reopened offline Itinerary shows explicit network-needed state and retry without crashing',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final seedStore = SharedPreferencesItinerarySnapshotStore(
        clock: () => DateTime.utc(2026, 11, 30, 10, 15),
      );
      await seedStore.saveSnapshot(_buildHanoiSavingItinerary());

      final offlineClient = _OfflineFailingApiClient(
        offlineError: const ApiClientException('Mất kết nối mạng (offline)'),
      );

      await tester.pumpWidget(
        TravelApp(
          apiClient: offlineClient,
          destinationsApiClient: offlineClient,
          reviewsApiClient: offlineClient,
          snapshotStore: SharedPreferencesItinerarySnapshotStore(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở offline'));
      await tester.pumpAndSettle();

      final videoButtons = find.text('Xem Video Review');
      expect(videoButtons, findsWidgets);
      await tester.ensureVisible(videoButtons.first);
      await tester.tap(videoButtons.first);
      await tester.pumpAndSettle();

      expect(find.byType(ReviewVideoFeed), findsOneWidget);
      expect(offlineClient.reviewsCalls, 1);
      expect(
        find.text('Video Review cần kết nối mạng — không đảm bảo xem offline'),
        findsOneWidget,
      );
      expect(
        find.text('Không thể tải Video Review — cần kết nối mạng'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Phạm vi offline chỉ hỗ trợ lịch trình đã lưu trên thiết bị'),
        findsOneWidget,
      );
      expect(find.text('Thử lại'), findsOneWidget);

      // Retry while still offline stays safely in network-needed state.
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(offlineClient.reviewsCalls, 2);
      expect(
        find.text('Không thể tải Video Review — cần kết nối mạng'),
        findsOneWidget,
      );

      // Network-needed state lives inside the Video tab (no pushed route).
      expect(
        tester
            .widget<LiquidGlassBottomBar>(find.byType(LiquidGlassBottomBar))
            .selectedTab,
        TravelTab.video,
      );
      expect(find.byType(LiquidGlassBottomBar).hitTestable(), findsOneWidget);

      // Back to Trang chủ: the reopened snapshot is still there, nothing generated.
      await tester.tap(find.byKey(const ValueKey('shell-tab-Trang chủ')));
      await tester.pumpAndSettle();

      expect(find.byType(ReviewVideoFeed), findsNothing);
      expect(find.text('Hà Nội • 2 ngày'), findsOneWidget);
      expect(find.textContaining('Đang xem bản lưu offline'), findsOneWidget);
      expect(offlineClient.generateCalls, 0);
    },
  );

  testWidgets(
    'TravelApp has no login, signup, auth, or cloud sync controls and keeps saved snapshots strictly local',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final apiClient = _OfflineFailingApiClient(
        itineraryResponse: _buildHanoiSavingItinerary(),
      );
      final store = SharedPreferencesItinerarySnapshotStore(
        clock: () => DateTime.utc(2026, 11, 30, 11, 0),
      );

      await tester.pumpWidget(
        TravelApp(
          apiClient: apiClient,
          destinationsApiClient: apiClient,
          reviewsApiClient: apiClient,
          snapshotStore: store,
        ),
      );
      await tester.pumpAndSettle();

      void expectNoAuthOrSyncControls() {
        for (final forbiddenLabel in const [
          'Đăng nhập',
          'Đăng ký',
          'Đăng xuất',
          'Login',
          'Sign in',
          'Sign up',
          'Đồng bộ ngay',
          'Cloud sync',
        ]) {
          expect(find.textContaining(forbiddenLabel), findsNothing);
        }
        expect(find.byIcon(Icons.login), findsNothing);
        expect(find.byIcon(Icons.logout), findsNothing);
        expect(find.byIcon(Icons.sync), findsNothing);
        expect(find.byIcon(Icons.cloud_sync), findsNothing);
        expect(find.byIcon(Icons.person_outline), findsNothing);
      }

      // 1. Planner home screen has zero auth/sync controls.
      expectNoAuthOrSyncControls();

      // Generate & save locally.
      await tester.ensureVisible(find.text('Tạo lịch trình'));
      await tester.tap(find.text('Tạo lịch trình'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Lưu offline'));
      await tester.tap(find.text('Lưu offline'));
      await tester.pumpAndSettle();

      // Verify snapshot is stored strictly under local SharedPreferences key.
      final prefs = await SharedPreferences.getInstance();
      final rawLocal = prefs.getString(
        SharedPreferencesItinerarySnapshotStore.defaultStorageKey,
      );
      expect(rawLocal, isNotNull);
      expect(rawLocal, contains('ha-noi'));
      expect(apiClient.generateCalls, 1);

      // 2. SavedItinerariesScreen has zero auth/sync controls and shows local-only notice.
      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();

      expectNoAuthOrSyncControls();
      expect(
        find.textContaining('Các bản lưu nằm trên thiết bị (không đồng bộ máy chủ trong MVP)'),
        findsOneWidget,
      );

      // 3. Reopened offline Itinerary keeps zero auth/sync controls & local-only notice.
      await tester.tap(find.text('Mở offline'));
      await tester.pumpAndSettle();

      expectNoAuthOrSyncControls();
      expect(
        find.textContaining('không đồng bộ máy chủ trong MVP'),
        findsOneWidget,
      );
      expect(apiClient.generateCalls, 1);
    },
  );
}
