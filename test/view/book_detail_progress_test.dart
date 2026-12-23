import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/reader_preferences.dart';
import 'package:book/route/routes.dart';
import 'package:book/view/book/book_detail.dart';
import 'package:book/view/book/chapter_list_page.dart';
import 'package:dio/dio.dart';
import 'package:fluro/fluro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart' show Bookmark;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  testWidgets(
    'book detail refreshes cloud progress and opens the chosen chapter',
    (tester) async {
      const bookId = 72;
      const owner = 610;
      final platformBook = PlatformBook(id: bookId, title: '海港故事');
      final info = PlatformBookDetail(book: platformBook).toBookInfo();
      await PlatformSession.save(
        token: 'fixture',
        user: PlatformUser(ucode: owner),
      );
      addTearDown(PlatformSession.clear);
      var chapterId = 0;
      var progressReads = 0;
      final openedIndexes = <String?>[];
      final openedIds = <String?>[];
      final openedOffsets = <String?>[];
      await const LocalReaderBookmarkStore().save(info.id, [
        const Bookmark(
          chapterIndex: 1,
          charOffset: 37,
          chapterTitle: '旧书签标题',
          createdAt: 0,
        ),
        const Bookmark(
          chapterIndex: 1,
          charOffset: 4,
          chapterTitle: '海港初见',
          createdAt: 1,
        ),
      ]);
      final api = PlatformApi(
        dio: Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (request, handler) {
                final params = request.queryParameters;
                final route = params['r'];
                if (route == 'reading-progress') {
                  expect(params['owner'], owner);
                  expect(params['book_id'], bookId);
                  progressReads++;
                }
                final data = switch (route) {
                  'book/reviews' => {
                    'book_id': bookId,
                    'page': 1,
                    'next_page': null,
                    'total': 0,
                    'public_count': 0,
                    'list': [],
                    'write_block_reason': '',
                  },
                  'catalog' => {
                    'book_id': bookId,
                    'list': [
                      {
                        'id': 721,
                        'title': '海港初见',
                        'words': 2026,
                        'update_time': '2026-12-04 17:20:00',
                      },
                      {
                        'id': 735,
                        'title': '灯塔来信',
                        'is_free': false,
                        'update_time': '2026-12-03 11:10:00',
                      },
                    ],
                  },
                  'reading-progress' => {
                    'progress': {
                      'book_id': bookId,
                      'chapter_id': chapterId,
                      'offset': chapterId == 0 ? 0 : 36,
                      'updated_at': 2000 + chapterId,
                    },
                  },
                  _ => throw StateError('unexpected route: $route'),
                };
                handler.resolve(
                  Response(
                    requestOptions: request,
                    data: {'code': 0, 'data': data},
                  ),
                );
              },
            ),
          ),
      );
      final router = FluroRouter();
      Routes.router = router;
      router.define(
        Routes.read,
        handler: Handler(
          handlerFunc: (_, params) {
            expect(params['read']!.single, contains(info.id));
            openedIndexes.add(params['index']?.single);
            openedIds.add(params['chapterId']?.single);
            openedOffsets.add(params['offset']?.single);
            return const Scaffold(body: Text('阅读测试页'));
          },
        ),
      );
      router.define(
        Routes.chapters,
        handler: Handler(
          handlerFunc: (_, _) => ChapterListPage(info, api: api),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            onGenerateRoute: router.generator,
            home: BookDetail(info, api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('开始阅读'), findsOneWidget);
      expect(progressReads, 1);

      await tester.tap(find.text('开始阅读'));
      await tester.pumpAndSettle();
      expect(find.text('阅读测试页'), findsOneWidget);
      chapterId = 721;
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.text('继续阅读'), findsOneWidget);
      expect(progressReads, 2);
      expect(openedIndexes, [null]);

      await tester.tap(find.text('目录').first);
      await tester.pumpAndSettle();
      FontWeight? chapterWeight(String title) =>
          tester.widget<Text>(find.text(title)).style?.fontWeight;
      expect(chapterWeight('海港初见'), FontWeight.w600);
      expect(chapterWeight('灯塔来信'), FontWeight.w400);
      expect(find.text('2026字 · 2026-12-04'), findsOneWidget);
      expect(find.byTooltip('未订阅'), findsOneWidget);

      await tester.tap(find.text('倒序'));
      await tester.enterText(find.byType(TextField), '灯塔');
      await tester.pumpAndSettle();
      expect(find.text('海港初见'), findsNothing);
      await tester.tap(find.text('灯塔来信'));
      await tester.pumpAndSettle();
      expect(openedIndexes, [null, '1']);
      chapterId = 735;
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(chapterWeight('灯塔来信'), FontWeight.w600);

      await tester.tap(find.text('最新'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('海港初见')).dy,
        lessThan(tester.getTopLeft(find.text('灯塔来信')).dy),
      );

      await tester.tap(find.text('足迹'));
      await tester.pumpAndSettle();
      expect(find.text('上次阅读'), findsOneWidget);
      await tester.tap(find.text('灯塔来信'));
      await tester.pumpAndSettle();
      expect(openedIndexes, [null, '1', null]);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('书签'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('旧书签标题'));
      await tester.pumpAndSettle();
      expect(openedIndexes, [null, '1', null, '1']);
      expect(openedIds, [null, '735', null, '735']);
      expect(openedOffsets, [null, null, null, '37']);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('海港初见'));
      await tester.pumpAndSettle();
      expect(openedIndexes.last, '0');
      expect(openedIds.last, '721');
      expect(openedOffsets.last, '4');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reader can reopen while a superseded catalog refresh is pending',
    (tester) async {
      const bookId = 82;
      final info = PlatformBookDetail(
        book: PlatformBook(id: bookId),
      ).toBookInfo();
      await PlatformSession.save(
        token: 'catalog',
        user: PlatformUser(ucode: 612),
      );
      addTearDown(PlatformSession.clear);
      var loads = 0;
      var readers = 0;
      final oldCatalog = Completer<List<PlatformChapter>>();
      final newCatalog = Completer<List<PlatformChapter>>();
      final api = _CatalogApi(
        chapters: () {
          loads++;
          return switch (loads) {
            1 => Future.value([PlatformChapter(id: 4, title: '目录原文')]),
            2 => oldCatalog.future,
            _ => newCatalog.future,
          };
        },
        progress: (_, _) async => const PlatformReadingProgressResult(),
      );
      final router = FluroRouter();
      Routes.router = router;
      router.define(
        Routes.read,
        handler: Handler(
          handlerFunc: (_, _) {
            readers++;
            return const Scaffold(body: Text('阅读测试页'));
          },
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: router.generator,
          home: ChapterListPage(info, api: api),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('目录原文'));
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(loads, 2);

      await tester.tap(find.text('目录原文'));
      await tester.pumpAndSettle();
      expect(readers, 2);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(loads, 3);
      newCatalog.complete([PlatformChapter(id: 4, title: '最新目录')]);
      await tester.pumpAndSettle();
      oldCatalog.complete([PlatformChapter(id: 4, title: '过期目录')]);
      await tester.pumpAndSettle();
      expect(find.text('最新目录'), findsOneWidget);
      expect(find.text('过期目录'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'changing accounts clears history before the new progress arrives',
    (tester) async {
      const bookId = 83;
      final info = PlatformBookDetail(
        book: PlatformBook(id: bookId),
      ).toBookInfo();
      await PlatformSession.save(
        token: 'first',
        user: PlatformUser(ucode: 613),
      );
      addTearDown(PlatformSession.clear);
      final newProgress = Completer<PlatformReadingProgressResult>();
      final api = _CatalogApi(
        chapters: () async => [
          PlatformChapter(id: 4, title: '第一章'),
          PlatformChapter(id: 7, title: '第二章'),
        ],
        progress: (id, account) async {
          if (account?.id == 614) return newProgress.future;
          return const PlatformReadingProgressResult(
            progress: PlatformReadingProgress(
              bookId: bookId,
              chapterId: 4,
              offset: 0,
              updatedAt: 1,
            ),
          );
        },
      );
      await tester.pumpWidget(
        MaterialApp(home: ChapterListPage(info, api: api)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('足迹'));
      await tester.pumpAndSettle();
      expect(find.text('第一章'), findsOneWidget);

      await PlatformSession.save(
        token: 'second',
        user: PlatformUser(ucode: 614),
      );
      await tester.pump();
      expect(find.text('第一章'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      newProgress.complete(
        const PlatformReadingProgressResult(
          progress: PlatformReadingProgress(
            bookId: bookId,
            chapterId: 7,
            offset: 0,
            updatedAt: 2,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('第一章'), findsNothing);
      expect(find.text('第二章'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _CatalogApi extends PlatformApi {
  _CatalogApi({required this.chapters, required this.progress});

  final Future<List<PlatformChapter>> Function() chapters;
  final Future<PlatformReadingProgressResult> Function(int, PlatformAccount?)
  progress;

  @override
  Future<List<PlatformChapter>> allChapters(int bookId) => chapters();

  @override
  Future<PlatformReadingProgressResult> readingProgress(
    int bookId, {
    PlatformAccount? account,
  }) => progress(bookId, account);
}
