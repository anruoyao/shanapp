import 'package:book/common/local_store.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/view/book/book_detail.dart';
import 'package:book/widgets/daily_reading_strip.dart';
import 'package:dio/dio.dart';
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

  testWidgets('empty shelf shows hot books and opens the selected detail', (
    tester,
  ) async {
    var retry = false;
    final api = PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              final route = request.queryParameters['r'];
              if (route == 'books') {
                expect(request.queryParameters['sort'], 'hot');
                if (!retry) {
                  retry = true;
                  handler.resolve(
                    Response(requestOptions: request, data: {'code': 503}),
                  );
                  return;
                }
              }
              final data = switch (route) {
                'books' => {
                  'list': [
                    {
                      'id': 41,
                      'title': '每日热门作品',
                      'author': '推荐作者',
                      'cover': '',
                      'category': '都市',
                      'state': '完结',
                      'words': 72000,
                    },
                  ],
                  'total': 1,
                  'page': 1,
                  'pages': 1,
                },
                'book' => {
                  'id': 41,
                  'title': '每日热门作品',
                  'author': '推荐作者',
                  'cover': '',
                  'description': '推荐作品简介。',
                  'category': '都市',
                  'state': '完结',
                  'words': 72000,
                  'visits': 18000,
                  'chapter_count': 12,
                  'tags': ['成长'],
                  'first_chapter': {'chapter_id': 401, 'title': '第一章'},
                  'latest_chapter': {'chapter_id': 412, 'title': '第十二章'},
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

    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: DailyReadingStrip(shelf: const <Book>[], api: api),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('每日导读'), findsOneWidget);
    await tester.tap(find.text('重试加载导读'));
    await tester.pumpAndSettle();
    expect(find.text('每日热门作品'), findsOneWidget);
    await tester.tap(find.text('每日热门作品'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PlatformBookDetailPage>(find.byType(PlatformBookDetailPage))
          .bookId,
      41,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('推荐作品简介。', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shelf recommendations use the first three platform books', (
    tester,
  ) async {
    final shelf = [
      for (var id = 1; id <= 4; id++)
        PlatformBook(
          id: id,
          title: '书架作品$id',
          author: '作者$id',
          state: id.isEven ? '完结' : '连载',
        ).toBook(),
    ];
    var hotRequestCount = 0;
    final api = PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              hotRequestCount++;
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {
                    'code': 0,
                    'data': {
                      'list': [
                        {'id': 99, 'title': '热门补位'},
                      ],
                      'total': 1,
                      'page': 1,
                      'pages': 1,
                    },
                  },
                ),
              );
            },
          ),
        ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyReadingStrip(shelf: shelf, api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('书架作品1').hitTestable(), findsOneWidget);
    await tester.fling(find.byType(ListView), const Offset(-620, 0), 1600);
    await tester.pumpAndSettle();
    expect(find.text('书架作品3').hitTestable(), findsOneWidget);
    expect(find.text('书架作品4'), findsNothing);
    expect(find.text('热门补位'), findsNothing);
    expect(hotRequestCount, 0);
  });
}
