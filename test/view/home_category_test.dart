import 'dart:ui' as ui;

import 'package:book/common/app_colors.dart';
import 'package:book/common/local_store.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/model/home_model.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_book_reviews.dart';
import 'package:book/platform/platform_book_support.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/book_detail.dart';
import 'package:book/view/book/category_page.dart';
import 'package:book/view/book/home_page.dart';
import 'package:extended_image/extended_image.dart' show ExtendedImage;
import 'package:fluro/fluro.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  testWidgets(
    'home swaps channels, swipes trend books and opens the selected ID',
    (tester) async {
      await _setPhoneSize(tester);
      final api = _CatalogApi();
      final theme = buildWeReadTheme(dark: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeModelProvider.overrideWith((_) => HomeModel(api: api)),
          ],
          child: MaterialApp(theme: theme, home: const HomePage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('人气第一本'), findsOneWidget);
      final trend = find.byKey(const ValueKey('home-trend-carousel'));
      await tester.drag(trend, const Offset(-115, 0));
      await tester.pumpAndSettle();
      expect(find.text('人气第二本'), findsOneWidget);
      await tester.tap(find.text('人气第二本'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        tester
            .widget<PlatformBookDetailPage>(find.byType(PlatformBookDetailPage))
            .bookId,
        102,
      );
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      await tester.drag(find.text('编辑力荐'), const Offset(0, -530));
      await tester.pumpAndSettle();
      expect(find.text('唯一热度书目'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final semantics = tester.ensureSemantics();
      await tester.pump();
      final boys = find.widgetWithText(TextButton, '男频');
      final girls = find.widgetWithText(TextButton, '女频');
      ui.Tristate selection(Finder tab) => tester
          .getSemantics(tab)
          .getSemanticsData()
          .flagsCollection
          .isSelected;
      expect(selection(boys), ui.Tristate.isTrue);
      expect(selection(girls), ui.Tristate.isFalse);
      for (final tab in [boys, girls]) {
        expect(tester.getSize(tab).width, greaterThanOrEqualTo(44));
        expect(tester.getSize(tab).height, greaterThanOrEqualTo(44));
      }
      expect(
        tester.widget<TextButton>(boys).style!.foregroundColor!.resolve({}),
        theme.bottomNavigationBarTheme.selectedItemColor,
      );
      await tester.tap(girls);
      await tester.pumpAndSettle();
      expect(selection(boys), ui.Tristate.isFalse);
      expect(selection(girls), ui.Tristate.isTrue);
      semantics.dispose();
      expect(api.channels, ['boy', 'girl']);
      expect(find.text('女频畅销书'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-trend-carousel')), findsNothing);
    },
  );

  testWidgets('book cover tint extends behind the toolbar and actions', (
    tester,
  ) async {
    await _setPhoneSize(tester);
    const coverUrl = 'https://example.invalid/detail-cover.jpg';
    final cacheKey = await ExtendedImage.network(
      coverUrl,
      cacheWidth: (84 * tester.view.devicePixelRatio).round(),
      retries: 1,
      timeRetry: const Duration(milliseconds: 500),
    ).image.obtainKey(ImageConfiguration.empty);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(Colors.blue, BlendMode.src);
    final picture = recorder.endRecording();
    final cover = picture.toImageSync(84, 112);
    picture.dispose();
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.putIfAbsent(
      cacheKey,
      () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: cover))),
    );
    addTearDown(() => imageCache.evict(cacheKey));

    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ProviderScope(
          child: MaterialApp(
            home: BookDetail(
              BookInfo(id: 'book_899', name: '背景验证', coverUrl: coverUrl),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.text('签约作品'), findsNothing);

    final subscribe = find.widgetWithText(InkWell, '订阅').first;
    final actionY = tester.getTopLeft(subscribe).dy.floor() + 4;
    final introY = tester.getTopLeft(find.text('暂无作品简介。')).dy.floor();
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage();
      try {
        final pixels = (await image.toByteData())!;
        int redAt(int x, int y) => pixels.getUint8((y * image.width + x) * 4);
        final toolbarRed = redAt(180, 20);
        final headerRed = redAt(180, 90);
        final actionRed = redAt(150, actionY);
        final introRed = redAt(180, introY);
        expect(toolbarRed, lessThan(245));
        expect(headerRed, lessThan(245));
        expect(actionRed, greaterThan(headerRed));
        expect(actionRed, lessThan(253));
        expect(introRed, 255);
      } finally {
        image.dispose();
      }
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'book details prioritize editor and catalog and load native reviews',
    (tester) async {
      await _setPhoneSize(tester);
      final api = _CatalogApi();
      final info = BookInfo(
        id: PlatformConfig.bookKey(900),
        name: '详情测试书',
        author: '测试作者',
        category: '都市',
        description: '${List.filled(8, '简介内容。').join()}第三行内容在折叠时隐藏。',
        status: '连载',
        updatedAt: '2026-12-04',
        words: 68000,
        ratingCount: 12000,
        collectionCount: 38,
        recommendationCount: 7,
        support: PlatformBookSupport.tryParse({
          'recommend': 12,
          'urge': 2,
          'monthly': 4,
          'tips': {
            'coins': 80,
            'fans': [
              {'nickname': '支持书友', 'coins': '80'},
            ],
          },
        }),
        chapterCount: 26,
        paidBook: true,
        signed: true,
        tags: ['都市', '游戏'],
        authorTitle: '大神',
        authorBio: '暂无作者简介',
        authorBookCount: 1,
        editorName: '编辑甲',
        teamName: '编辑团队甲',
        latestChapter: '第二十六章 新篇',
      );
      final router = FluroRouter();
      Routes.router = router;
      router.define(
        Routes.chapters,
        handler: Handler(
          handlerFunc: (context, params) => const Scaffold(body: Text('目录测试页')),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [shelfModelProvider.overrideWith((_) => _DetailShelf())],
          child: MaterialApp(home: BookDetail(info, api: api)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('主页'), findsOneWidget);
      expect(find.text('详情测试书'), findsOneWidget);
      expect(find.text('6.8万字 | 1.2万点击 | 38收藏'), findsOneWidget);
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.text('编辑甲'), findsOneWidget);
      expect(find.text('编辑团队 · 编辑团队甲'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('本书编辑')).dy,
        lessThan(tester.getTopLeft(find.text('作品简介')).dy),
      );
      expect(find.text('最新 · 第二十六章 新篇'), findsOneWidget);
      final actions = _expectUniformDetailActions(tester);
      await tester.tap(actions.last);
      await tester.pumpAndSettle();
      expect(find.text('详情测试书'), findsOneWidget);
      await tester.tap(actions.first);
      await tester.pumpAndSettle();
      expect(find.text('已收藏'), findsOneWidget);
      await tester.tap(actions[2]);
      await tester.pumpAndSettle();
      expect(find.text('目录测试页'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.text('已收藏'), findsOneWidget);
      expect(find.text('支持作品'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final expandLink = find.textContaining('展开', findRichText: true).first;
      await tester.ensureVisible(expandLink);
      final paragraph = tester.renderObject<RenderParagraph>(expandLink);
      final plainText = paragraph.text.toPlainText();
      final linkStart = plainText.lastIndexOf('展开');
      final linkBoxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: linkStart, extentOffset: linkStart + 2),
      );
      expect(linkBoxes, isNotEmpty);
      await tester.tapAt(
        tester.getTopLeft(expandLink) + linkBoxes.first.toRect().center,
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('第三行内容在折叠时隐藏', findRichText: true),
        findsOneWidget,
      );
      final detailsList = find.byType(ListView).first;
      final reviewsTitle = find.text('书评（1）');
      for (var i = 0; i < 5 && reviewsTitle.evaluate().isEmpty; i++) {
        await tester.drag(detailsList, const Offset(0, -520));
        await tester.pumpAndSettle();
      }
      expect(reviewsTitle, findsOneWidget);
      expect(find.text('粉丝贡献榜'), findsOneWidget);
      expect(find.text('发红包'), findsOneWidget);
      expect(find.text('原生书评内容'), findsOneWidget);
      expect(find.text('写书评'), findsOneWidget);
      expect(api.reviewBookIds, [900]);

      await tester.ensureVisible(find.text('开始阅读'));
      expect(find.text('开始阅读'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('book details render at tablet width', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final info = BookInfo(
      id: 'book_901',
      name: '宽屏详情书',
      author: '测试作者',
      category: '都市',
      description: List.filled(10, '宽屏布局验证简介文字。').join(),
      status: '连载',
      words: 42000,
      ratingCount: 8200,
      collectionCount: 11,
      chapterCount: 12,
      recommendationCount: 3,
      support: PlatformBookSupport.tryParse({
        'recommend': 3,
        'urge': 0,
        'monthly': 0,
      }),
      signed: true,
      tags: ['都市', '游戏'],
    );
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: BookDetail(info))),
    );
    await tester.pumpAndSettle();
    expect(find.text('宽屏详情书'), findsOneWidget);
    expect(find.text('支持作品'), findsOneWidget);
    _expectUniformDetailActions(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'directory opens scoped shelves and works reset paging on filters',
    (tester) async {
      await _setPhoneSize(tester);
      final api = _CatalogApi();
      await tester.pumpWidget(
        MaterialApp(
          home: CategoryPage(initialChannel: 'boy', api: api),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('共27部'), findsOneWidget);
      await tester.tap(find.text('女生'));
      await tester.pumpAndSettle();
      expect(find.text('这个频道暂无作品'), findsOneWidget);
      await tester.tap(find.text('男生'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('玄幻'));
      await tester.pumpAndSettle();
      expect(api.storeIds, [11]);
      expect(find.text('热门推荐'), findsOneWidget);
      expect(find.text('门店推荐四'), findsOneWidget);
      expect(find.text('门店推荐五'), findsNothing);
      await tester.tap(find.text('更多').first);
      await tester.pumpAndSettle();
      expect(find.text('门店推荐五'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('完本'));
      await tester.pumpAndSettle();
      expect(api.bookQueries, [(11, 'update', 'finished', 1)]);
      expect(find.text('共2部'), findsOneWidget);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(api.bookQueries.last, (11, 'update', 'finished', 2));
      expect(find.text('第2页作品'), findsOneWidget);
      expect(find.text('没有更多了'), findsOneWidget);

      await tester.tap(find.text('人气最高'));
      await tester.pumpAndSettle();
      expect(api.bookQueries.last, (11, 'hot', 'finished', 1));
      expect(find.text('第2页作品'), findsNothing);
      await tester.tap(find.text('连载'));
      await tester.pumpAndSettle();
      expect(api.bookQueries.last, (11, 'hot', 'serial', 1));
      expect(find.text('暂时无法读取作品'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(api.bookQueries.last, (11, 'hot', 'serial', 1));
      expect(find.text('共0部'), findsOneWidget);
      expect(find.text('暂无内容'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

List<Finder> _expectUniformDetailActions(WidgetTester tester) {
  final row = find
      .ancestor(of: find.text('签约作品'), matching: find.byType(Row))
      .at(1);
  final labels = [
    for (final label in ['收藏', '订阅', '目录', '签约作品'])
      find.descendant(of: row, matching: find.text(label)),
  ];
  expect(tester.getSize(row).height, 44);
  for (final label in labels.take(3)) {
    final button = find
        .ancestor(of: label, matching: find.byType(InkWell))
        .first;
    expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
  }
  final top = tester.getTopLeft(labels.first).dy;
  for (final label in labels) {
    final cell = find.ancestor(of: label, matching: find.byType(Row)).first;
    final icon = find.descendant(of: cell, matching: find.byType(Icon));
    expect(tester.getSize(icon), const Size.square(16));
    expect(tester.getTopLeft(label).dy, top);
    expect(tester.getCenter(icon).dx, lessThan(tester.getCenter(label).dx));
  }
  return labels;
}

class _DetailShelf extends ShelfModel {
  @override
  Future<void> modifyShelf(Book book) async {
    shelf = [book];
    notifyListeners();
  }
}

Future<void> _setPhoneSize(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

class _CatalogApi extends PlatformApi {
  final channels = <String>[];
  final storeIds = <int>[];
  final reviewBookIds = <int>[];
  final bookQueries = <(int, String, String, int)>[];
  bool _failedSerial = false;

  @override
  Future<PlatformBookReviewPage> bookReviews(int bookId, {int page = 1}) async {
    reviewBookIds.add(bookId);
    return PlatformBookReviewPage(
      reviews: const [
        PlatformBookReview(id: 91, author: '书友甲', text: '原生书评内容'),
      ],
      page: page,
      publicCount: 1,
      writeBlockReason: '',
    );
  }

  @override
  Future<PlatformHome> home({String? channel}) async {
    channel ??= 'boy';
    channels.add(channel);
    if (channel == 'girl') {
      return PlatformHome(
        channel: channel,
        bestsellers: [PlatformBook(id: 201, title: '女频畅销书')],
      );
    }
    return PlatformHome(
      trend: [
        PlatformBook(id: 101, title: '人气第一本'),
        PlatformBook(id: 102, title: '人气第二本'),
      ],
      recommendations: {
        'bjlj': [PlatformBook(id: 103, title: '编辑书目')],
        'rdjx': [
          PlatformBook(
            id: 104,
            title: '唯一热度书目',
            author: '测试作者',
            description: '用于检查单数书目的占位和两行简介。',
          ),
        ],
        'hrlz': [PlatformBook(id: 105, title: '连载书目')],
      },
    );
  }

  @override
  Future<List<PlatformCategory>> categories({String? channel}) async => [
    PlatformCategory(id: 11, name: '玄幻', channel: 'boy', bookCount: 27),
  ];

  @override
  Future<PlatformCategoryStore> categoryStore(
    int categoryId, {
    String? channel,
  }) async {
    storeIds.add(categoryId);
    return PlatformCategoryStore(
      shelves: {
        'hot': [
          for (final (index, suffix) in ['一', '二', '三', '四', '五'].indexed)
            PlatformBook(id: 300 + index, title: '门店推荐$suffix'),
        ],
      },
    );
  }

  @override
  Future<PlatformBookPage> books({
    int categoryId = 0,
    String sort = 'update',
    String state = 'all',
    int page = 1,
    String? channel,
  }) async {
    bookQueries.add((categoryId, sort, state, page));
    if (state == 'serial') {
      if (!_failedSerial) {
        _failedSerial = true;
        throw PlatformApiException(500, '暂时无法读取作品');
      }
      return PlatformBookPage();
    }
    return PlatformBookPage(
      list: [PlatformBook(id: 400 + page, title: '第$page页作品')],
      total: 2,
      page: page,
      pages: 2,
    );
  }
}
