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
  });

  final bool boughtFull;
  final bool insufficient;
  final bool already;
  final String reason;
  final int price;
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
              purchases.add(Map<String, dynamic>.from(request.data as Map));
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
          ],
        ),
      ),
    ),
  );
}
