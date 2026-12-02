import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/main.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/theme/app_theme.dart';
import 'package:travelapp/widgets/liquid_glass_bottom_bar.dart';

double _luminance(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

class _FakeClient
    implements
        ItineraryApiClient,
        DestinationsApiClient,
        PlaceReviewsApiClient {
  Completer<Itinerary>? pendingGenerate;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) {
    final pending = pendingGenerate;
    if (pending != null) return pending.future;
    return Future.value(
      Itinerary(
        destinationId: request.destinationId,
        destinationName: 'Đà Lạt',
        daysCount: request.days,
        budgetMode: request.budgetMode,
        preferences: request.preferences,
        currency: 'VND',
        totalEstCost: 1530000,
        costBreakdown: const CostBreakdown(
          food: 450000,
          tickets: 120000,
          movement: 160000,
          lodging: 800000,
        ),
        estCostIsEstimate: true,
        costLabel: 'Ước tính tham khảo',
        days: const [],
      ),
    );
  }

  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    return DestinationsPage(
      offset: offset,
      limit: limit,
      totalCount: 1,
      hasMore: false,
      items: const [
        DestinationSummary(
          destinationId: 'da-lat',
          name: 'Đà Lạt',
          province: 'Lâm Đồng',
          placeCount: 2,
          verifiedReviewCount: 0,
          unverifiedReviewCount: 1,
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
      totalCount: 0,
      hasMore: false,
      items: const [],
    );
  }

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
    return DestinationReviewsPage(
      destinationId: destinationId,
      totalCount: 1,
      hasMore: false,
      requiresNetwork: true,
      items: const [
        ReviewFeedItem(
          placeId: 'dl-an-cafe',
          placeName: 'An Cafe',
          placeType: PlaceType.eating,
          budgetTier: BudgetTier.saving,
          estCost: 45000,
          lat: 11.94,
          lng: 108.44,
          reviewId: 'rev-1',
          sourceUrl: 'https://example.com/review/1',
          attribution: '@du_lieu_mau (TikTok)',
          verificationStatus: ReviewVerificationStatus.unverified,
          cleanedSummary: 'Quán nhiều cây xanh.',
          highlightedFoods: ['Cà phê'],
          costTips: ['35.000 VND/ly'],
        ),
      ],
    );
  }
}

Future<_FakeClient> _pumpApp(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  bool disableAnimations = true,
  _FakeClient? client,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = client ?? _FakeClient();
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(tester.view).copyWith(
        platformBrightness: brightness,
        disableAnimations: disableAnimations,
      ),
      child: TravelApp(
        apiClient: api,
        destinationsApiClient: api,
        reviewsApiClient: api,
        snapshotStore: InMemoryItinerarySnapshotStore(),
        favoritePlacesStore: InMemoryFavoritePlacesStore(),
      ),
    ),
  );
  // Looping Lottie never settles when motion is allowed.
  if (disableAnimations) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(seconds: 1));
  }
  return api;
}

void _expectBarLabelsReadable(WidgetTester tester, Brightness expected) {
  for (final tab in TravelTab.values) {
    final label = find.descendant(
      of: find.byType(LiquidGlassBottomBar),
      matching: find.text(tab.label),
    );
    final context = tester.element(label);
    final theme = Theme.of(context);
    expect(theme.brightness, expected, reason: tab.label);
    final backdrop = Color.alphaBlend(
      AppTheme.glassOf(context).liquidCapsuleFill,
      theme.scaffoldBackgroundColor,
    );
    expect(
      _contrast(tester.widget<Text>(label).style!.color!, backdrop),
      greaterThanOrEqualTo(4.5),
      reason: tab.label,
    );
  }
}

({Color background, Color foreground}) _ctaColors(WidgetTester tester) {
  final material = tester.widget<Material>(
    find
        .descendant(
          of: find.ancestor(
            of: find.text('Tạo lịch trình'),
            matching: find.byType(FilledButton),
          ),
          matching: find.byType(Material),
        )
        .first,
  );
  return (background: material.color!, foreground: material.textStyle!.color!);
}

Future<ui.Image> _renderFrame(LottieComposition composition, double progress) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  LottieDrawable(composition)
    ..setProgress(progress)
    ..draw(canvas, const Rect.fromLTWH(0, 0, 120, 120));
  return recorder.endRecording().toImage(120, 120);
}

void main() {
  testWidgets(
    'Video tab renders in the dark theme scope even when the device is Light, with readable menu labels',
    (tester) async {
      await _pumpApp(tester);
      _expectBarLabelsReadable(tester, Brightness.light);

      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();

      final title = find.text('Video Review • Đà Lạt');
      expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
      final videoScaffold = tester.widget<Scaffold>(
        find.ancestor(of: title, matching: find.byType(Scaffold)).first,
      );
      final background = videoScaffold.backgroundColor!;
      expect(
        background.a,
        1.0,
        reason: 'opaque so the light aurora never shows',
      );
      expect(_luminance(background), lessThan(0.05));
      _expectBarLabelsReadable(tester, Brightness.dark);

      await tester.tap(find.text('Trang chủ'));
      await tester.pumpAndSettle();
      _expectBarLabelsReadable(tester, Brightness.light);
    },
  );

  test(
    'Lottie assets are self-contained, multi-frame and visibly animate',
    () async {
      for (final name in ['empty', 'loading', 'saved_offline']) {
        final bytes = File('assets/lottie/$name.json').readAsBytesSync();
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        expect(json['assets'], isEmpty, reason: name);

        // Lottie ignores the alpha channel of fill colours; translucency must use `o`.
        void checkFills(Object? node) {
          if (node is Map) {
            if (node['ty'] == 'fl') {
              final color = (node['c'] as Map)['k'] as List;
              expect(color[3], 1, reason: '$name fill alpha must be 1');
            }
            node.values.forEach(checkFills);
          } else if (node is List) {
            node.forEach(checkFills);
          }
        }

        checkFills(json['layers']);

        final composition = await LottieComposition.fromBytes(bytes);
        expect(
          composition.endFrame - composition.startFrame,
          greaterThan(1),
          reason: name,
        );
        expect(
          composition.layers.length,
          greaterThanOrEqualTo(2),
          reason: name,
        );

        final a = await (await _renderFrame(composition, 0)).toByteData();
        final b = await (await _renderFrame(composition, 0.5)).toByteData();
        var changed = 0;
        for (var i = 3; i < a!.lengthInBytes; i += 4) {
          if ((a.getUint8(i) - b!.getUint8(i)).abs() > 40) changed++;
        }
        expect(
          changed,
          greaterThan(120 * 120 * 0.03),
          reason: '$name must visibly move between frames',
        );
      }
    },
  );

  testWidgets(
    'Empty-state Lottie animates when motion is allowed, static when reduced',
    (tester) async {
      await _pumpApp(tester, disableAnimations: false);
      var lottie = tester.widget<Lottie>(find.byType(Lottie).first);
      expect(lottie.animate, isTrue);
  
      await _pumpApp(tester);
      lottie = tester.widget<Lottie>(find.byType(Lottie).first);
      expect(lottie.animate, isFalse);
      expect(find.byType(Lottie), findsWidgets);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'Primary CTA enabled vs disabled differ visibly and stay >= 4.5:1 ($brightness)',
      (tester) async {
        final client = _FakeClient()..pendingGenerate = Completer<Itinerary>();
        await _pumpApp(tester, brightness: brightness, client: client);

        final enabled = _ctaColors(tester);
        expect(
          _contrast(enabled.foreground, enabled.background),
          greaterThanOrEqualTo(4.5),
        );

        await tester.ensureVisible(find.text('Tạo lịch trình'));
        await tester.tap(find.text('Tạo lịch trình'));
        await tester.pump();

        final disabled = _ctaColors(tester);
        expect(disabled.background, isNot(enabled.background));
        expect(disabled.background.a, 1.0);
        expect(
          _contrast(disabled.foreground, disabled.background),
          greaterThanOrEqualTo(4.5),
        );
      },
    );
  }

  testWidgets(
    'At 375x812 BudgetMode toggle, cost chips and review-sheet copy button keep labels on one line',
    (tester) async {
      await _pumpApp(tester);

      void expectSingleLine(Finder text) {
        final paragraph = tester.renderObject<RenderParagraph>(text);
        final lineHeight = paragraph.text.style!.fontSize! * 1.6;
        expect(
          tester.getSize(text).height,
          lessThan(lineHeight),
          reason: paragraph.text.toPlainText(),
        );
      }

      expectSingleLine(find.text('Tiết kiệm'));
      expectSingleLine(find.text('Thoải mái'));

      await tester.ensureVisible(find.text('Tạo lịch trình'));
      await tester.tap(find.text('Tạo lịch trình'));
      await tester.pumpAndSettle();
      for (final label in ['Ăn uống:', 'Vé:', 'Di chuyển:', 'Lưu trú:']) {
        final chip = find.textContaining(label);
        await tester.ensureVisible(chip.first);
        expectSingleLine(chip.first);
      }

      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      final tip = tester.renderObject<RenderParagraph>(
        find.textContaining('Tip chi phí:'),
      );
      expect(tip.didExceedMaxLines, isFalse, reason: 'tip line ellipsised');

      await tester.tap(find.byKey(const Key('video-detail-sheet-button-0')));
      await tester.pumpAndSettle();
      final copy = find.descendant(
        of: find.byKey(const Key('review-detail-copy-source')),
        matching: find.byType(Text),
      );
      expectSingleLine(copy);
      expectSingleLine(
        find.descendant(
          of: find.byKey(const Key('review-detail-open-source')),
          matching: find.byType(Text),
        ),
      );
    },
  );

  testWidgets(
    'Last item on Trang chủ, Khám phá and Đã lưu scrolls fully above the floating menu bar',
    (tester) async {
      await _pumpApp(tester);
      for (final tab in ['Trang chủ', 'Khám phá', 'Đã lưu']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        final scrollable = find.byType(Scrollable).hitTestable().first;
        await tester.fling(scrollable, const Offset(0, -4000), 4000);
        await tester.pumpAndSettle();

        final state = tester.state<ScrollableState>(scrollable);
        expect(state.position.pixels, state.position.maxScrollExtent);
        final bar = tester.getRect(find.byType(LiquidGlassBottomBar));
        final lastTextBottom = find
            .descendant(of: scrollable, matching: find.byType(RichText))
            .evaluate()
            .map((e) {
              final box = e.renderObject! as RenderBox;
              return box.localToGlobal(Offset(0, box.size.height)).dy;
            })
            .reduce(math.max);
        expect(lastTextBottom, lessThanOrEqualTo(bar.top), reason: tab);
      }
    },
  );
}
