import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/theme/app_motion.dart';
import 'package:travelapp/theme/app_theme.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/liquid_glass_bottom_bar.dart';
import 'package:travelapp/widgets/lottie_state_view.dart';
import 'package:travelapp/widgets/staggered_entrance.dart';

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize(color.r);
  final g = linearize(color.g);
  final b = linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color a, Color b) {
  final lumA = _relativeLuminance(a);
  final lumB = _relativeLuminance(b);
  final lighter = math.max(lumA, lumB);
  final darker = math.min(lumA, lumB);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  test('Aurora Mist light and Night Obsidian dark themes satisfy tokens and >= 4.5:1 contrast', () {
    final light = AppTheme.auroraMist();
    final dark = AppTheme.nightObsidian();

    expect(light.brightness, Brightness.light);
    expect(light.colorScheme.primary, const Color(0xFF0EA5E9));
    expect(light.colorScheme.secondary, const Color(0xFFEA580C));
    expect(light.colorScheme.onSurface, const Color(0xFF0C4A6E));
    expect(light.scaffoldBackgroundColor, const Color(0xFFF0F9FF));

    expect(
      _contrastRatio(light.colorScheme.onSurface, light.scaffoldBackgroundColor),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(light.colorScheme.onPrimary, light.colorScheme.primary),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(light.colorScheme.onSecondary, light.colorScheme.secondary),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(light.colorScheme.onTertiary, light.colorScheme.tertiary),
      greaterThanOrEqualTo(4.5),
    );
    final lightButtonFg = light.outlinedButtonTheme.style?.foregroundColor
        ?.resolve(<WidgetState>{});
    expect(lightButtonFg, isNotNull);
    expect(
      _contrastRatio(lightButtonFg!, light.scaffoldBackgroundColor),
      greaterThanOrEqualTo(4.5),
    );

    expect(dark.brightness, Brightness.dark);
    expect(dark.colorScheme.primary, const Color(0xFF38BDF8));
    expect(dark.colorScheme.secondary, const Color(0xFFFB923C));
    expect(dark.colorScheme.onSurface, const Color(0xFFF8FAFC));
    expect(
      _contrastRatio(dark.colorScheme.onSurface, dark.scaffoldBackgroundColor),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('AppMotion enforces directional curves, < 500ms stagger cap, and disableAnimations fallback', (
    WidgetTester tester,
  ) async {
    expect(AppMotion.capsuleGlideDuration.inMilliseconds, inInclusiveRange(240, 270));
    expect(AppMotion.staggerCap.inMilliseconds, lessThan(500));
    expect(AppMotion.decelerateCurve, isNot(Curves.linear));
    expect(AppMotion.accelerateCurve, isNot(Curves.linear));
    expect(AppMotion.standardCurve, isNot(Curves.linear));

    late Duration normalDuration;
    late Duration reducedDuration;
    late bool normalReducedFlag;
    late bool activeReducedFlag;

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: false),
        child: Builder(
          builder: (context) {
            normalReducedFlag = AppMotion.isReducedMotion(context);
            normalDuration = AppMotion.resolveDuration(
              context,
              AppMotion.capsuleGlideDuration,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(normalReducedFlag, isFalse);
    expect(normalDuration, AppMotion.capsuleGlideDuration);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(
          builder: (context) {
            activeReducedFlag = AppMotion.isReducedMotion(context);
            reducedDuration = AppMotion.resolveDuration(
              context,
              AppMotion.capsuleGlideDuration,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(activeReducedFlag, isTrue);
    expect(reducedDuration, Duration.zero);
  });

  testWidgets('Hybrid Liquid Glass primitives render BackdropFilter + RepaintBoundary without GPU shaders', (
    WidgetTester tester,
  ) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.auroraMist(),
        home: AuroraBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const GlassSurface(
                    child: Text('Glass Card Content'),
                  ),
                  const SizedBox(height: 16),
                  LiquidGlassCapsule(
                    onTap: () => tapped = true,
                    child: const Text('Liquid Action'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Glass Card Content'), findsOneWidget);
    expect(find.text('Liquid Action'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    expect(find.byType(RepaintBoundary), findsWidgets);

    await tester.tap(find.text('Liquid Action'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
  });

  testWidgets('LottieStateView renders loading, savedOffline, and empty local JSON assets and honors disableAnimations', (
    WidgetTester tester,
  ) async {
    for (final state in LottieVisualState.values) {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.auroraMist(),
            home: Scaffold(
              body: LottieStateView(
                state: state,
                title: 'State ${state.name}',
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('State ${state.name}'), findsOneWidget);
      final lottie = tester.widget<Lottie>(find.byType(Lottie));
      expect(lottie.animate, isFalse);
    }
  });

  testWidgets('TravelApp wires Aurora Mist light and Night Obsidian dark adaptive themes at root', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(platformBrightness: Brightness.light),
        child: TravelApp(),
      ),
    );
    await tester.pumpAndSettle();

    final lightTheme = Theme.of(
      tester.element(find.byType(LiquidGlassBottomBar)),
    );
    expect(lightTheme.brightness, Brightness.light);
    expect(lightTheme.colorScheme.primary, const Color(0xFF0EA5E9));
    final selectedTabText = tester.widget<Text>(find.text('Trang chủ'));
    expect(
      _contrastRatio(
        selectedTabText.style!.color!,
        const Color(0xFFDBEAFE),
      ),
      greaterThanOrEqualTo(4.5),
    );

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(platformBrightness: Brightness.dark),
        child: TravelApp(),
      ),
    );
    await tester.pumpAndSettle();

    final darkTheme = Theme.of(
      tester.element(find.byType(LiquidGlassBottomBar)),
    );
    expect(darkTheme.brightness, Brightness.dark);
    expect(darkTheme.colorScheme.primary, const Color(0xFF38BDF8));

    // Verify morphing capsule glide uses 260ms easeOutCubic when animations enabled.
    final animatedPill = tester.widget<AnimatedPositioned>(
      find.byType(AnimatedPositioned),
    );
    expect(animatedPill.duration, AppMotion.capsuleGlideDuration);
    expect(animatedPill.curve, isNot(Curves.linear));
  });

  testWidgets('5-tab Liquid Glass shell has >= 48dp touch targets at 375px width and preserves state across tab switches', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiClient = _FakeShellApiClient();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: TravelApp(
          apiClient: apiClient,
          destinationsApiClient: apiClient,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // All 5 Vietnamese tabs are rendered with >= 48dp touch height.
    for (final label in const [
      'Trang chủ',
      'Bản đồ',
      'Video',
      'Khám phá',
      'Đã lưu',
    ]) {
      expect(find.text(label), findsOneWidget);
      final tabRect = tester.getRect(find.byKey(ValueKey('shell-tab-$label')));
      expect(tabRect.height, greaterThanOrEqualTo(48));
      expect(tabRect.width, greaterThanOrEqualTo(44));
    }

    // Mutate state on Trang chủ: switch BudgetMode to comfort and generate Itinerary.
    await tester.tap(find.text('Thoải mái (comfort)'));
    await tester.ensureVisible(find.text('Tạo Itinerary'));
    await tester.tap(find.text('Tạo Itinerary'));
    await tester.pumpAndSettle();

    expect(find.text('Hồ Xuân Hương'), findsOneWidget);

    // Switch to Bản đồ, select Ngày 1 chip, switch away and back to verify Bản đồ state persists.
    await tester.tap(find.text('Bản đồ'));
    await tester.pumpAndSettle();
    expect(find.text('Bản đồ • Đà Lạt'), findsOneWidget);
    await tester.tap(find.text('Ngày 1 (1 Place)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Video'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Video Review'), findsWidgets);

    await tester.tap(find.text('Khám phá'));
    await tester.pumpAndSettle();
    expect(find.text('Khám phá Destination'), findsOneWidget);

    await tester.tap(find.text('Đã lưu'));
    await tester.pumpAndSettle();
    expect(find.text('Itinerary đã lưu (Offline)'), findsOneWidget);

    await tester.tap(find.text('Bản đồ'));
    await tester.pumpAndSettle();
    final day1Chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Ngày 1 (1 Place)'),
    );
    expect(day1Chip.selected, isTrue);

    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();

    // State on Trang chủ is preserved across switches.
    expect(find.text('Hồ Xuân Hương'), findsOneWidget);
    expect(find.textContaining('BudgetMode: comfort'), findsOneWidget);
    expect(apiClient.generateCalls, 1);

    // Verify StaggeredEntrance controller disposal with animations enabled.
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: false),
        child: MaterialApp(
          theme: AppTheme.auroraMist(),
          home: const Scaffold(
            body: StaggeredEntrance(
              index: 2,
              child: Text('Staggered Card'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Staggered Card'), findsOneWidget);

    // Unmount cleanly verifies AnimationController disposal without ticker errors.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'TravelShell sets extendBody: true and clears floating LiquidGlassBottomBar on Video overlays at 375x812 and 800x600',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final apiClient = _FakeShellApiClient();

    for (final size in const [Size(375, 812), Size(800, 600)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MediaQuery(
          key: ValueKey('shell-extend-body-${size.width}x${size.height}'),
          data: const MediaQueryData(disableAnimations: true),
          child: TravelApp(
            apiClient: apiClient,
            destinationsApiClient: apiClient,
            reviewsApiClient: apiClient,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shellScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(shellScaffold.extendBody, isTrue);

      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      final bottomBarRect = tester.getRect(find.byType(LiquidGlassBottomBar));
      final openSourceButtonRect =
          tester.getRect(find.byKey(const Key('video-open-source-button-0')));
      final sourceUrlTextRect = tester.getRect(
        find.text('https://www.tiktok.com/@dalatangi/video/731001'),
      );

      expect(openSourceButtonRect.bottom, lessThanOrEqualTo(bottomBarRect.top));
      expect(sourceUrlTextRect.bottom, lessThanOrEqualTo(bottomBarRect.top));
    }
  });
}

class _FakeShellApiClient
    implements ItineraryApiClient, DestinationsApiClient, PlaceReviewsApiClient {
  int generateCalls = 0;

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(
    String placeId, {
    int offset = 0,
    int limit = 5,
  }) async {
    return PlaceReviewsPage(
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
    return const DestinationReviewsPage(
      destinationId: 'da-lat',
      totalCount: 1,
      hasMore: false,
      requiresNetwork: true,
      items: [
        ReviewFeedItem(
          placeId: 'dl-ho-xuan-huong',
          placeName: 'Hồ Xuân Hương',
          placeType: PlaceType.sightseeing,
          budgetTier: BudgetTier.saving,
          estCost: 0,
          lat: 11.9416,
          lng: 108.4419,
          reviewId: 'rev-shell-1',
          sourceUrl: 'https://www.tiktok.com/@dalatangi/video/731001',
          attribution: '@dalatangi (TikTok)',
          verificationStatus: ReviewVerificationStatus.verified,
          cleanedSummary: 'Không khí mát mẻ quanh hồ.',
          highlightedFoods: [],
          costTips: [],
        ),
      ],
    );
  }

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
          placeCount: 1,
          verifiedReviewCount: 1,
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
    return const PlacesPage(
      destinationId: 'da-lat',
      offset: 0,
      limit: 20,
      totalCount: 1,
      hasMore: false,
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
      ],
    );
  }

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    generateCalls += 1;
    return Itinerary(
      destinationId: request.destinationId,
      destinationName: 'Đà Lạt',
      daysCount: request.days,
      budgetMode: request.budgetMode,
      preferences: request.preferences,
      currency: 'VND',
      totalEstCost: 0,
      costBreakdown: const CostBreakdown(
        food: 0,
        tickets: 0,
        movement: 0,
        lodging: 0,
      ),
      estCostIsEstimate: true,
      costLabel:
          'Chi phí ước tính tham khảo (dữ liệu Place trong DB), không phải giá cam kết.',
      days: const [
        ItineraryDay(
          dayNumber: 1,
          dayEstCost: 0,
          costBreakdown: CostBreakdown(
            food: 0,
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
          ],
        ),
      ],
    );
  }
}
