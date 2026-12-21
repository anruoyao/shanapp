import 'dart:convert';

import 'package:book/common/local_store.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_book_support.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_rewards.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/book/book_support_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _bookId = 92;
const _account = (id: 17, token: 'support-fixture');
const _wallet = {
  'score': 50,
  'checked_in': true,
  'tickets': {'recommend': 1, 'urge': 2, 'monthly': 3},
};
const _support = {
  'recommend': 18,
  'urge': 7,
  'monthly': 3,
  'tips': {
    'coins': 280,
    'fans': [
      {'nickname': '海风', 'coins': '200'},
      {'nickname': '灯塔', 'coins': 80},
    ],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  test('public support survives detail route JSON in server order', () {
    final detail = PlatformBookDetail.fromJson({
      'id': _bookId,
      'recommendation_count': 90,
      'support': _support,
    });
    final info = BookInfo.fromJson(jsonDecode(jsonEncode(detail.toBookInfo())));
    expect(info.recommendationCount, 90);
    expect(info.support?.tickets[PlatformTicket.recommend], 18);
    expect(info.support?.tipCoins, 280);
    expect(info.support?.fans.map((row) => row.coins), [200, 80]);
    expect(PlatformBookDetail.fromJson({'support': []}).support, isNull);
  });

  test(
    'vote posts the ticket type and applies a 409 wallet snapshot',
    () async {
      final api = _api((options, handler) {
        expect(options.queryParameters['r'], 'book/ticket-redeem');
        expect(options.method, 'POST');
        expect(options.headers['Authorization'], 'Bearer ${_account.token}');
        expect(options.data, {
          'book_id': _bookId,
          'type': 'monthly',
          'request_id': matches(r'^[0-9a-f]{32}$'),
        });
        _reply(options, handler, {
          'wallet': _wallet,
          'book': _support,
        }, code: 409);
      });
      final request = PlatformSupportRequest.vote(
        _bookId,
        PlatformTicket.monthly,
      );
      await expectLater(
        api.supportBook(_account, request),
        throwsA(
          isA<PlatformApiException>().having(
            (error) => PlatformSupportResult.fromJson(error.data).wallet?.score,
            'snapshot score',
            50,
          ),
        ),
      );
    },
  );

  testWidgets(
    'a timed-out tip reopens with the same payload and refreshes coins',
    (tester) async {
      await PlatformSession.save(
        token: _account.token,
        user: PlatformUser(ucode: _account.id),
      );
      addTearDown(PlatformSession.clear);
      final submitted = <Object?>[];
      final updated = <PlatformBookSupport>[];
      final api = _api((options, handler) {
        switch (options.queryParameters['r']) {
          case 'me':
            _reply(options, handler, {
              'ucode': _account.id,
              'jinbi': submitted.isEmpty ? 500 : 400,
            });
          case 'book/tip':
            expect(
              options.headers['Authorization'],
              'Bearer ${_account.token}',
            );
            submitted.add(options.data);
            if (submitted.length == 1) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
            } else {
              _reply(options, handler, {
                'wallet': _wallet,
                'book': _support,
                'reward': null,
              });
            }
          default:
            fail('unexpected route ${options.queryParameters}');
        }
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => BookSupportPage(
                        api: api,
                        bookId: _bookId,
                        title: '海港故事',
                        onUpdated: updated.add,
                      ),
                    ),
                  ),
                  child: const Text('打开打赏'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('打开打赏'));
      await tester.pumpAndSettle();
      expect(find.text('可用金币 500'), findsOneWidget);
      await tester.tap(find.text('打赏'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(find.text('重试确认'), findsOneWidget);
      expect(updated, isEmpty);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开打赏'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重试确认'));
      await tester.pumpAndSettle();

      expect(submitted, hasLength(2));
      expect(submitted.first, {
        'book_id': _bookId,
        'coins': 100,
        'request_id': matches(r'^[0-9a-f]{32}$'),
      });
      expect(submitted.last, submitted.first);
      expect(updated.single.tipCoins, 280);
      expect(find.text('可用金币 400'), findsOneWidget);
      expect(PlatformSession.user?.jinbi, 400);
      expect(find.text('重试确认'), findsNothing);
    },
  );
}

PlatformApi _api(
  void Function(RequestOptions, RequestInterceptorHandler) onRequest,
) => PlatformApi(
  dio: Dio()..interceptors.add(InterceptorsWrapper(onRequest: onRequest)),
);

void _reply(
  RequestOptions options,
  RequestInterceptorHandler handler,
  Object data, {
  int code = 0,
}) {
  handler.resolve(
    Response(requestOptions: options, data: {'code': code, 'data': data}),
  );
}
