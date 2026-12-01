import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/theme/app_motion.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/staggered_entrance.dart';

class _PendingItineraryApiClient implements ItineraryApiClient {
  _PendingItineraryApiClient(this.handler);

  final Future<Itinerary> Function(GenerateItineraryRequest request) handler;
  int generateCalls = 0;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) {
    generateCalls += 1;
    return handler(request);
  }
}

Itinerary _buildSampleTrip() {
  return const Itinerary(
    destinationId: 'da-lat',
    destinationName: 'Đà Lạt',
    daysCount: 1,
    budgetMode: BudgetMode.saving,
    preferences: ['good_food'],
    currency: 'VND',
    totalEstCost: 140000,
    costBreakdown: CostBreakdown(
      food: 40000,
      tickets: 100000,
      movement: 0,
      lodging: 0,
    ),
    estCostIsEstimate: true,
    costLabel:
        'Chi phí ước tính tham khảo (dữ liệu Place trong DB + ước lượng di chuyển), không phải giá cam kết.',
    days: [
      ItineraryDay(
        dayNumber: 1,
        dayEstCost: 140000,
        costBreakdown: CostBreakdown(
          food: 40000,
          tickets: 100000,
          movement: 0,
          lodging: 0,
        ),
        items: [
          ItineraryItem(
            order: 1,
            timeSlot: TimeSlot.morning,
            placeId: 'dl-vuon-hoa',
            name: 'Vườn Hoa Thành Phố',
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
            timeSlot: TimeSlot.lunch,
            placeId: 'dl-banh-mi-xiu-mai',
            name: 'Bánh Mì Xíu Mại Bé Linh',
            placeType: PlaceType.eating,
            budgetTier: BudgetTier.saving,
            lat: 11.9389,
            lng: 108.4352,
            avgDurationMins: 35,
            estCost: 40000,
            priceMin: 25000,
            priceMax: 45000,
            movementEstCost: 0,
            movementMode: MovementMode.none,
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
    ],
  );
}

void main() {
  test(
    'SharedPreferencesFavoritePlacesStore persists, deduplicates, reloads, and removes favorite Places locally',
    () async {
      SharedPreferences.setMockInitialValues({});
      var tick = 0;
      DateTime nextClock() {
        tick += 1;
        return DateTime.utc(2026, 12, 1, 10, 0, tick);
      }

      final store = SharedPreferencesFavoritePlacesStore(clock: nextClock);
      expect(await store.listFavorites(), isEmpty);

      final first = FavoritePlace(
        placeId: 'dl-ho-xuan-huong',
        destinationName: 'Đà Lạt',
        name: 'Hồ Xuân Hương',
        placeType: PlaceType.sightseeing,
        budgetTier: BudgetTier.saving,
        currency: 'VND',
        estCost: 0,
        priceMin: 0,
        priceMax: 0,
        avgDurationMins: 60,
        lat: 11.9416,
        lng: 108.4419,
        verificationStatus: ReviewVerificationStatus.verified,
        savedAt: nextClock(),
      );
      final second = FavoritePlace(
        placeId: 'dl-banh-mi-xiu-mai',
        destinationName: 'Đà Lạt',
        name: 'Bánh Mì Xíu Mại Bé Linh',
        placeType: PlaceType.eating,
        budgetTier: BudgetTier.saving,
        currency: 'VND',
        estCost: 40000,
        priceMin: 25000,
        priceMax: 45000,
        avgDurationMins: 35,
        lat: 11.9389,
        lng: 108.4352,
        verificationStatus: ReviewVerificationStatus.unverified,
        savedAt: nextClock(),
      );

      await store.saveFavorite(first);
      await store.saveFavorite(second);
      // Saving the same placeId again must update instead of duplicating.
      await store.saveFavorite(first);

      final reloadedStore = SharedPreferencesFavoritePlacesStore(clock: nextClock);
      final listed = await reloadedStore.listFavorites();
      expect(listed.length, 2);
      expect(listed[0].placeId, 'dl-ho-xuan-huong');
      expect(listed[1].placeId, 'dl-banh-mi-xiu-mai');
      expect(listed[1].verificationStatus, ReviewVerificationStatus.unverified);
      expect(await reloadedStore.isFavorite('dl-ho-xuan-huong'), isTrue);

      final toggledOff = await reloadedStore.toggleFavorite(first);
      expect(toggledOff, isFalse);

      final afterRemoveStore = SharedPreferencesFavoritePlacesStore();
      final remaining = await afterRemoveStore.listFavorites();
      expect(remaining.length, 1);
      expect(remaining.single.placeId, 'dl-banh-mi-xiu-mai');
      expect(await afterRemoveStore.isFavorite('dl-ho-xuan-huong'), isFalse);
    },
  );

  testWidgets(
    'Trang chủ renders Glassmorphism cards, Lottie empty/loading/savedOffline states, staggered reveals, and reduced-motion fallback while preserving domain badges',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final completer = Completer<Itinerary>();
      final apiClient = _PendingItineraryApiClient((_) => completer.future);
      final snapshotStore = InMemoryItinerarySnapshotStore(
        clock: () => DateTime.utc(2026, 12, 1, 10, 15),
      );
      final favoriteStore = InMemoryFavoritePlacesStore();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            snapshotStore: snapshotStore,
            favoritePlacesStore: favoriteStore,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // AuroraBackdrop + GlassSurface input card + Lottie empty state before generation.
      expect(find.byType(AuroraBackdrop), findsOneWidget);
      expect(find.byType(GlassSurface), findsWidgets);
      final emptyView = tester.widget<LottieStateView>(
        find.byType(LottieStateView),
      );
      expect(emptyView.state, LottieVisualState.empty);
      final emptyLottie = tester.widget<Lottie>(find.byType(Lottie));
      expect(emptyLottie.animate, isFalse);

      // Trigger generation -> Lottie loading state + honest pre-indexed copy.
      await tester.ensureVisible(find.text('Tạo Itinerary'));
      await tester.tap(find.text('Tạo Itinerary'));
      await tester.pump();

      expect(
        find.text('Đang lập Itinerary từ dữ liệu Place và Review đã lập chỉ mục...'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('itinerary-loading-skeleton')), findsOneWidget);
      final loadingView = tester.widget<LottieStateView>(
        find.byType(LottieStateView),
      );
      expect(loadingView.state, LottieVisualState.loading);

      completer.complete(_buildSampleTrip());
      await tester.pumpAndSettle();

      // Staggered reveals + preserved BudgetMode, BudgetTier, CostBreakdown, est_cost disclaimer, and Chưa kiểm chứng badge.
      expect(find.byType(StaggeredEntrance), findsWidgets);
      expect(find.textContaining('BudgetMode: saving'), findsOneWidget);
      expect(find.textContaining('Mức giá Place: saving'), findsOneWidget);
      expect(find.textContaining('Ăn uống: 40.000 VND'), findsWidgets);
      expect(find.textContaining('Chi phí ước tính tham khảo'), findsOneWidget);
      expect(find.text('Chưa kiểm chứng'), findsOneWidget);

      // Save offline -> Lottie savedOffline confirmation state.
      await tester.ensureVisible(find.text('Lưu offline'));
      await tester.tap(find.text('Lưu offline'));
      await tester.pumpAndSettle();

      final savedView = tester.widget<LottieStateView>(
        find.byType(LottieStateView),
      );
      expect(savedView.state, LottieVisualState.savedOffline);
      expect(find.text('Lưu offline thành công'), findsOneWidget);
      expect(find.textContaining('Đã lưu snapshot'), findsOneWidget);
    },
  );

  testWidgets(
    'Traveler bookmarks a Place on Trang chủ, reloads offline into Đã lưu with snapshots + favorite Places, removes favorite, and reopens snapshot with zero API calls',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final onlineClient = _PendingItineraryApiClient(
        (_) async => _buildSampleTrip(),
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(apiClient: onlineClient),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Tạo Itinerary'));
      await tester.tap(find.text('Tạo Itinerary'));
      await tester.pumpAndSettle();
      expect(onlineClient.generateCalls, 1);

      await tester.ensureVisible(find.text('Lưu offline'));
      await tester.tap(find.text('Lưu offline'));
      await tester.pumpAndSettle();

      final favButton = find.byKey(
        const ValueKey('favorite-toggle-dl-banh-mi-xiu-mai'),
      );
      await tester.ensureVisible(favButton);
      await tester.tap(favButton);
      await tester.pumpAndSettle();

      expect(find.text('(2)'), findsOneWidget);

      // Relaunch offline with failing API client and fresh SharedPreferences-backed stores.
      final offlineClient = _PendingItineraryApiClient(
        (_) => throw Exception('Offline'),
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            key: const ValueKey('offline-relaunch'),
            apiClient: offlineClient,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('(2)'), findsOneWidget);

      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();

      // Offline-scope boundary copy explicitly notes Video / live data require network.
      expect(
        find.textContaining('Video Review và dữ liệu trực tiếp cần kết nối mạng'),
        findsOneWidget,
      );
      expect(
        find.textContaining('không đồng bộ máy chủ trong MVP'),
        findsOneWidget,
      );

      // Both offline Itinerary snapshot and locally saved favorite Place are visible.
      expect(find.text('Đà Lạt • 1 ngày'), findsOneWidget);
      expect(find.text('Mở offline'), findsOneWidget);
      expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);
      expect(find.textContaining('Chưa kiểm chứng'), findsWidgets);
      expect(find.textContaining('25.000 VND – 45.000 VND'), findsOneWidget);

      // Remove favorite Place cleanly.
      final removeFav = find.byTooltip('Bỏ lưu Place yêu thích');
      await tester.ensureVisible(removeFav);
      await tester.tap(removeFav);
      await tester.pumpAndSettle();

      expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsNothing);
      expect(
        find.text('Chưa có Place yêu thích nào được lưu offline.'),
        findsOneWidget,
      );
      expect(find.text('(1)'), findsOneWidget);
      expect(
        await SharedPreferencesFavoritePlacesStore().listFavorites(),
        isEmpty,
      );

      // Reopen saved snapshot offline with zero API calls.
      final reopenBtn = find.text('Mở offline');
      await tester.ensureVisible(reopenBtn);
      await tester.tap(reopenBtn);
      await tester.pumpAndSettle();

      expect(offlineClient.generateCalls, 0);
      expect(find.textContaining('Đang xem snapshot offline'), findsOneWidget);
      expect(find.text('Vườn Hoa Thành Phố'), findsOneWidget);
    },
  );

  testWidgets(
    'Staggered reveals stay under 500ms, dispose cleanly when unmounted, and avoid overflow at 375px mobile width',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final apiClient = _PendingItineraryApiClient(
        (_) async => _buildSampleTrip(),
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: TravelApp(apiClient: apiClient),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Tạo Itinerary'));
      await tester.tap(find.text('Tạo Itinerary'));
      await tester.pump();

      final sampleContext = tester.element(find.byType(Scaffold).first);
      expect(
        AppMotion.staggerDelay(sampleContext, 99).inMilliseconds,
        lessThan(500),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('itinerary-result-1')), findsOneWidget);

      // Regenerating Itinerary bumps revision key so StaggeredEntrance replays cleanly.
      await tester.ensureVisible(find.text('Tạo Itinerary'));
      await tester.tap(find.text('Tạo Itinerary'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('itinerary-result-2')), findsOneWidget);

      final favButton = find.byKey(
        const ValueKey('favorite-toggle-dl-banh-mi-xiu-mai'),
      );
      await tester.ensureVisible(favButton);
      await tester.tap(favButton);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Bánh Mì Xíu Mại Bé Linh'), findsOneWidget);

      // Unmount while animations were exercised to confirm clean AnimationController disposal.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
