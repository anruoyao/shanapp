import 'package:book/common/local_store.dart';
import 'package:book/data/db/reader_database.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/book_detail.dart';
import 'package:book/view/book/book_shelf.dart';
import 'package:book/view/person/profile_page.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:dio/dio.dart';
import 'package:fluro/fluro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  tearDown(PlatformSession.clear);

  testWidgets(
    'shelf, book detail and profile stay in sync after retry and removal',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final db = await tester.runAsync(
        () => ReaderDatabase.openAt(
          inMemoryDatabasePath,
          factory: databaseFactoryFfiNoIsolate,
        ),
      );
      addTearDown(db!.close);
      final books = BookRepository(database: Future.value(db));
      final first = PlatformBook(id: 1, title: '海风试读');
      final second = PlatformBook(id: 2, title: '山路新书');
      final catalog = {first.id: first, second.id: second};
      await PlatformSession.save(
        token: 'fixture',
        user: PlatformUser(ucode: 100),
      );
      final cloud = {first.id};
      var unavailable = true;
      final api = PlatformApi(
        dio: Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (req, handler) {
                late Map<String, Object?> data;
                if (req.queryParameters['r'] == 'book/reviews') {
                  data = {
                    'code': 0,
                    'data': {
                      'book_id': req.queryParameters['book_id'],
                      'page': 1,
                      'next_page': null,
                      'total': 0,
                      'public_count': 0,
                      'list': [],
                      'write_block_reason': '',
                    },
                  };
                } else if (req.queryParameters['r'] == 'books') {
                  data = {
                    'code': 0,
                    'data': {'list': []},
                  };
                } else if (unavailable) {
                  data = {'code': 503, 'msg': '暂时无法同步书架'};
                } else if (req.method == 'POST') {
                  final changes = (req.data as Map)['changes'] as List;
                  for (final change in changes) {
                    final id = change['book_id'] as int;
                    if (change['present'] == true) {
                      cloud.add(id);
                    } else {
                      cloud.remove(id);
                    }
                  }
                  data = {
                    'code': 0,
                    'data': {'account_id': 100, 'unavailable_ids': []},
                  };
                } else {
                  data = {
                    'code': 0,
                    'data': {
                      'account_id': 100,
                      'list': [
                        for (final id in cloud)
                          {
                            'id': id,
                            'title': catalog[id]!.title,
                            'latest_chapter': '第一章',
                          },
                      ],
                    },
                  };
                }
                handler.resolve(Response(requestOptions: req, data: data));
              },
            ),
          ),
      );
      final model = ShelfModel(books: books, api: api);
      final router = FluroRouter();
      Routes.configureRoutes(router);
      Routes.router = router;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [shelfModelProvider.overrideWith((_) => model)],
          child: MaterialApp(
            builder: BotToastInit(),
            navigatorObservers: [BotToastNavigatorObserver()],
            onGenerateRoute: router.generator,
            home: Scaffold(
              body: BookShelf(api: api),
              floatingActionButton: Builder(
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BookDetail(
                            PlatformBookDetail(book: second).toBookInfo(),
                            api: api,
                          ),
                        ),
                      ),
                      child: const Text('打开详情'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(builder: (_) => const ProfilePage()),
                      ),
                      child: const Text('打开主页'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('暂时无法同步书架'), findsOneWidget);
      expect(find.text('书架空空如也'), findsOneWidget);

      unavailable = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('云书架已同步'), findsOneWidget);
      final guide = find.text('每日导读');
      expect(guide, findsOneWidget);
      expect(
        tester.getBottomLeft(guide).dy,
        lessThan(tester.getTopLeft(find.text('搜索书架或全网书籍')).dy),
      );
      expect(find.text('海风试读'), findsNWidgets(2));
      expect(find.text('未开始阅读'), findsOneWidget);

      await tester.tap(find.text('打开详情'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('收藏'));
      await tester.pumpAndSettle();
      expect(find.text('已收藏'), findsOneWidget);
      expect(cloud, {1, 2});
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('共 2 本'), findsOneWidget);

      await tester.tap(find.text('打开主页'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('山路新书'));
      expect(find.text('海风试读'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('列表模式'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.widgetWithText(Dismissible, '山路新书'),
        const Offset(-310, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('山路新书'), findsNothing);
      expect(cloud, {1});

      await tester.tap(find.byTooltip('书架整理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全选'));
      await tester.pump();
      expect(find.text('全不选'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(cloud, isEmpty);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.text('书架空空如也'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
