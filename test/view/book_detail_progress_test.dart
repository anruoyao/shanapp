import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/route/routes.dart';
import 'package:book/view/book/book_detail.dart';
import 'package:book/view/book/chapter_list_page.dart';
import 'package:dio/dio.dart';
import 'package:fluro/fluro.dart';
import 'package:flutter/material.dart';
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
                  'catalog' => {
                    'list': [
                      {'id': 721, 'title': '海港初见'},
                      {'id': 735, 'title': '灯塔来信'},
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
      await tester.tap(find.text('灯塔来信'));
      await tester.pumpAndSettle();
      expect(openedIndexes, [null, '1']);
      chapterId = 735;
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(chapterWeight('海港初见'), FontWeight.w400);
      expect(chapterWeight('灯塔来信'), FontWeight.w600);
      expect(tester.takeException(), isNull);
    },
  );
}
