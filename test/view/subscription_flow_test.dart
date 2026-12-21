import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/book/subscription_flow.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  setUp(() async {
    await PlatformSession.save(
      token: 'fixture',
      user: PlatformUser(ucode: 7, jinbi: 100, score: 8),
    );
  });
  tearDown(PlatformSession.clear);

  for (final fullBook in [false, true]) {
    testWidgets(
      fullBook
          ? 'full-book owner confirms supplement and retries'
          : 'chapter subscription updates wallet and retries',
      (tester) async {
        final fixture = _Fixture(boughtFull: fullBook);
        await tester.pumpWidget(fixture.app());
        await tester.tap(find.text('解锁'));
        await tester.pumpAndSettle();
        expect(find.text(fullBook ? '补订本书' : '订阅本章'), findsOneWidget);
        expect(fixture.purchases, isEmpty);
        await tester.tap(find.text('确认订阅'));
        await tester.pumpAndSettle();
        expect(fixture.purchases, [
          {'book_id': 42, if (!fullBook) 'chapter_id': 9},
        ]);
        expect(fixture.retries, 1);
        expect(PlatformSession.user?.jinbi, 95);
        expect(PlatformSession.user?.score, 8);
      },
    );
  }

  testWidgets('cancel leaves wallet and chapter untouched', (tester) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await tester.tap(find.text('解锁'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(fixture.purchases, isEmpty);
    expect(fixture.retries, 0);
    expect(PlatformSession.user?.jinbi, 100);
  });

  testWidgets('account switch while confirming prevents purchase', (
    tester,
  ) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await tester.tap(find.text('解锁'));
    await tester.pumpAndSettle();
    await PlatformSession.save(token: 'other', user: PlatformUser(ucode: 8));
    await tester.tap(find.text('确认订阅'));
    await tester.pumpAndSettle();
    expect(fixture.purchases, isEmpty);
    expect(fixture.retries, 0);
    expect(PlatformSession.user?.ucode, 8);
  });

  testWidgets(
    'insufficient balance offers recharge without retrying purchase',
    (tester) async {
      final fixture = _Fixture(insufficient: true);
      await tester.pumpWidget(fixture.app());
      await tester.tap(find.text('解锁'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认订阅'));
      await tester.pumpAndSettle();
      expect(find.text('金币不足'), findsOneWidget);
      expect(find.text('去充值'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(fixture.purchases, hasLength(1));
      expect(fixture.retries, 0);
      expect(PlatformSession.user?.jinbi, 100);
    },
  );

  testWidgets('full-book entry retries the current chapter after purchase', (
    tester,
  ) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await tester.tap(find.text('全书'));
    await tester.pumpAndSettle();
    expect(find.textContaining('预计消耗 50 金币'), findsOneWidget);
    await tester.tap(find.text('确认订阅'));
    await tester.pumpAndSettle();
    expect(fixture.purchases, [
      {'book_id': 42},
    ]);
    expect(fixture.retries, 1);
  });

  testWidgets('custom range buys only unpaid paid chapters from its range', (
    tester,
  ) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await tester.tap(find.text('范围'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('当前余额'), findsOneWidget);
    expect(find.text('100 金币'), findsOneWidget);
    expect(find.text('预计金币'), findsOneWidget);
    expect(find.text('10 金币'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      '2',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      '5',
    );
    expect(find.text('已选第 2 至 5 章，共 4 章；预计订阅 2 章未购买付费内容。'), findsOneWidget);
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('订阅所选章节'), findsOneWidget);
    expect(find.textContaining('预计消耗 10 金币'), findsOneWidget);
    await tester.tap(find.text('确认订阅'));
    await tester.pumpAndSettle();

    expect(fixture.purchases, [
      {'book_id': 42, 'chapter_id': 9},
      {'book_id': 42, 'chapter_id': 11},
    ]);
    expect(fixture.retries, 1);
    expect(PlatformSession.user?.jinbi, 95);
  });

  testWidgets('range presets update the inclusive chapter fields', (
    tester,
  ) async {
    final fixture = _Fixture(extraPayChapters: 20);
    await tester.pumpWidget(fixture.app());
    await tester.tap(find.text('范围'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('后 20 章'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      '2',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      '21',
    );
    expect(find.text('90 金币'), findsOneWidget);

    await tester.tap(find.text('后续章节'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      '25',
    );
    expect(find.text('110 金币'), findsOneWidget);

    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      '25',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'custom range stops on partial failure and retries completed access',
    (tester) async {
      final fixture = _Fixture(failChapterId: 11);
      await tester.pumpWidget(fixture.app());
      await tester.tap(find.text('范围'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('下一步'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认订阅'));
      await tester.pumpAndSettle();

      expect(fixture.purchases, [
        {'book_id': 42, 'chapter_id': 9},
        {'book_id': 42, 'chapter_id': 11},
      ]);
      expect(fixture.retries, 1);
      expect(find.textContaining('已处理 1 章，部分章节未完成'), findsOneWidget);
    },
  );

  testWidgets('custom range cancels if account changes at confirmation', (
    tester,
  ) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await tester.tap(find.text('范围'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    await PlatformSession.save(token: 'other', user: PlatformUser(ucode: 8));
    await tester.tap(find.text('确认订阅'));
    await tester.pumpAndSettle();

    expect(fixture.purchases, isEmpty);
    expect(fixture.retries, 0);
    expect(find.text('登录状态已变化，订阅操作已取消'), findsOneWidget);
  });

  for (final reason in ['expired', 'level', 'pay']) {
    testWidgets('does not purchase unsupported lock $reason', (tester) async {
      final fixture = _Fixture(reason: reason, price: reason == 'pay' ? 0 : 5);
      await tester.pumpWidget(fixture.app());
      await tester.tap(find.text('解锁'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(fixture.purchases, isEmpty);
      expect(fixture.retries, 0);
    });
  }

  testWidgets('already-owned response still checks chapter access', (
    tester,
  ) async {
    final fixture = _Fixture(already: true);
    await tester.pumpWidget(fixture.app());
    await tester.tap(find.text('解锁'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认订阅'));
    await tester.pumpAndSettle();
    expect(fixture.retries, 1);
    expect(find.text('当前内容已订阅'), findsOneWidget);
  });
}

class _Fixture {
  _Fixture({
    this.boughtFull = false,
    this.insufficient = false,
    this.already = false,
    this.reason = 'pay',
    this.price = 5,
    this.failChapterId,
    this.extraPayChapters = 0,
  });

  final bool boughtFull;
  final bool insufficient;
  final bool already;
  final String reason;
  final int price;
  final int? failChapterId;
  final int extraPayChapters;
  final flow = SubscriptionFlow();
  final purchases = <Map<String, dynamic>>[];
  int retries = 0;

  late final api = PlatformApi(
    dio: Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final route = request.queryParameters['r'];
            Object data;
            if (route == 'book') {
              data = {
                'id': 42,
                'title': '测试小说',
                'paid_book': true,
                'bought_full': boughtFull,
                'chapter_price': 5,
                'full_price': 50,
              };
            } else if (route == 'pay/subscribe') {
              expect(request.method, 'POST');
              expect(request.headers['Authorization'], 'Bearer fixture');
              final requestBody = request.data as Map;
              purchases.add(Map<String, dynamic>.from(requestBody));
              if (failChapterId != null &&
                  requestBody['chapter_id'] == failChapterId) {
                handler.resolve(
                  Response(
                    requestOptions: request,
                    data: {'code': 500, 'msg': '章节订阅失败'},
                  ),
                );
                return;
              }
              if (insufficient) {
                handler.resolve(
                  Response(
                    requestOptions: request,
                    data: {
                      'code': 402,
                      'msg': '余额不足',
                      'data': {'balance': 1, 'need_jinbi': 5},
                    },
                  ),
                );
                return;
              }
              data = {'balance': 95, 'already': already};
            } else {
              throw StateError('Unexpected route $route');
            }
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

  Future<void> retry() async {
    retries++;
  }

  Widget app() => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Column(
          children: [
            TextButton(
              onPressed: () => flow.unlockChapter(
                context,
                api,
                PlatformChapterContent(
                  bookId: 42,
                  chapterId: 9,
                  chapterTitle: '付费章节',
                  locked: true,
                  reason: reason,
                  price: price,
                ),
                retry,
              ),
              child: const Text('解锁'),
            ),
            TextButton(
              onPressed: () =>
                  flow.subscribeBook(context, api, 42, retry: retry),
              child: const Text('全书'),
            ),
            TextButton(
              onPressed: () => flow.subscribeChapterRange(
                context,
                api,
                42,
                catalog: [
                  PlatformChapter(id: 8, title: '免费章'),
                  PlatformChapter(id: 9, title: '付费章一', isFree: false),
                  PlatformChapter(
                    id: 10,
                    title: '已购章',
                    isFree: false,
                    bought: true,
                  ),
                  PlatformChapter(id: 11, title: '付费章二', isFree: false),
                  PlatformChapter(
                    id: 12,
                    title: '等级限制章',
                    isFree: false,
                    reason: 'level',
                  ),
                  ...List.generate(
                    extraPayChapters,
                    (index) => PlatformChapter(
                      id: 13 + index,
                      title: '追加付费章 ${index + 1}',
                      isFree: false,
                    ),
                  ),
                ],
                initialChapterId: 9,
                retry: retry,
              ),
              child: const Text('范围'),
            ),
          ],
        ),
      ),
    ),
  );
}
