import 'dart:async';
import 'dart:ui' as ui;

import 'package:book/common/app_colors.dart';
import 'package:book/model/home_model.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('banner auto-play wraps from the final book to the first', (
    tester,
  ) async {
    await _pumpBannerHome(tester, [
      PlatformBook(id: 1, title: '首本推荐'),
      PlatformBook(id: 2, title: '末本推荐'),
    ]);
    final semantics = tester.ensureSemantics();
    try {
      await tester.tap(find.bySemanticsLabel('第2条推荐'));
      await tester.pumpAndSettle();
      expect(_isSelected(tester, 2), isTrue);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 420));
      expect(_isSelected(tester, 1), isTrue);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'manual dot selection and swipe are not interrupted by autoplay',
    (tester) async {
      await _pumpBannerHome(tester, [
        PlatformBook(id: 1, title: '第一本推荐'),
        PlatformBook(id: 2, title: '第二本推荐'),
        PlatformBook(id: 3, title: '第三本推荐'),
      ]);
      final semantics = tester.ensureSemantics();
      try {
        await tester.tap(find.bySemanticsLabel('第2条推荐'));
        await tester.pumpAndSettle();
        expect(_isSelected(tester, 2), isTrue);

        final pageView = find.byKey(const ValueKey('home-banner-page-view'));
        await tester.timedDrag(
          pageView,
          const Offset(-200, 0),
          const Duration(seconds: 6),
        );
        await tester.pumpAndSettle();
        expect(
          [
            _isSelected(tester, 1),
            _isSelected(tester, 2),
            _isSelected(tester, 3),
          ],
          [false, false, true],
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'one banner shows one non-scrollable page with neutral surfaces',
    (tester) async {
      await _pumpBannerHome(tester, [PlatformBook(id: 1, title: '唯一推荐')]);

      final cardFinder = find.byKey(const ValueKey('home-banner-card'));
      final pageViewFinder = find.byKey(
        const ValueKey('home-banner-page-view'),
      );
      final palette = AppPalette.of(tester.element(cardFinder));
      final decoration =
          tester.widget<Container>(cardFinder).decoration! as BoxDecoration;
      expect(decoration.color, palette.sheet);
      expect(decoration.gradient, isNull);
      expect(decoration.border!.top.color, palette.cardBorder);

      final pageView = tester.widget<PageView>(pageViewFinder);
      expect(pageView.physics, isA<NeverScrollableScrollPhysics>());
      expect(find.bySemanticsLabel('第1条推荐'), findsNothing);
      expect(find.text('唯一推荐'), findsOneWidget);

      await tester.drag(pageViewFinder, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('唯一推荐'), findsOneWidget);
    },
  );

  testWidgets('loading banner uses the same neutral card surface', (
    tester,
  ) async {
    await _setPhoneSize(tester);
    final home = Completer<PlatformHome>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeModelProvider.overrideWith(
            (_) => HomeModel(api: _BannerApi((_) => home.future)),
          ),
        ],
        child: MaterialApp(
          theme: buildWeReadTheme(dark: false),
          home: const HomePage(),
        ),
      ),
    );

    final cardFinder = find.byKey(const ValueKey('home-banner-card'));
    expect(cardFinder, findsOneWidget);
    final palette = AppPalette.of(tester.element(cardFinder));
    final skeleton = tester.widget<Container>(cardFinder);
    final skeletonDecoration = skeleton.decoration! as BoxDecoration;
    final skeletonHeight = tester.getSize(cardFinder).height;
    expect(skeletonDecoration.color, palette.sheet);
    expect(skeletonDecoration.border!.top.color, palette.cardBorder);
    expect(
      tester
          .widget<ColoredBox>(
            find.descendant(of: cardFinder, matching: find.byType(ColoredBox)),
          )
          .color,
      palette.fill,
    );

    home.complete(PlatformHome(banners: [PlatformBook(id: 1, title: '加载完成')]));
    await tester.pumpAndSettle();
    final live = tester.widget<Container>(cardFinder);
    final liveDecoration = live.decoration! as BoxDecoration;
    expect(liveDecoration.color, palette.sheet);
    expect(tester.getSize(cardFinder).height, skeletonHeight);
  });
}

bool _isSelected(WidgetTester tester, int index) =>
    tester
        .getSemantics(find.bySemanticsLabel('第$index条推荐'))
        .getSemanticsData()
        .flagsCollection
        .isSelected ==
    ui.Tristate.isTrue;

Future<void> _pumpBannerHome(
  WidgetTester tester,
  List<PlatformBook> banners,
) async {
  await _setPhoneSize(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        homeModelProvider.overrideWith(
          (_) => HomeModel(
            api: _BannerApi((channel) async {
              return PlatformHome(channel: channel, banners: banners);
            }),
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildWeReadTheme(dark: false),
        home: const HomePage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _setPhoneSize(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

class _BannerApi extends PlatformApi {
  _BannerApi(this._loadHome);

  final Future<PlatformHome> Function(String channel) _loadHome;

  @override
  Future<PlatformHome> home({String? channel}) => _loadHome(channel ?? 'boy');
}
