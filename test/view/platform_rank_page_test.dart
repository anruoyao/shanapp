import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/view/book/platform_rank_page.dart';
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
  testWidgets('rank changes ignore stale results and use App wire filters', (
    tester,
  ) async {
    final requests = <RequestOptions>[];
    final responses = <Completer<Response<Object?>>>[];
    final api = PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              final response = Completer<Response<Object?>>();
              responses.add(response);
              response.future.then(handler.resolve);
            },
          ),
        ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PlatformRankPage(
          api: api,
          initialType: 'vote',
          channel: 'girl',
          categoryId: 12,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('打赏榜'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('总榜'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(requests, isNotEmpty, reason: tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).join(' | '));
    expect(requests.last.queryParameters, {
      'r': 'rank',
      'type': 'tip',
      'period': 'all',
      'channel': 'girl',
      'category_id': 12,
    });
    responses.last.complete(
      Response(
        requestOptions: requests.last,
        data: {
          'code': 0,
          'data': {
            'list': [
              {'id': 3, 'title': '新榜作品', 'rank_metric': 320},
            ],
          },
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('新榜作品'), findsOneWidget);
    expect(find.text('320金币'), findsOneWidget);
    for (var index = 0; index < responses.length - 1; index++) {
      responses[index].complete(
        Response(
          requestOptions: requests[index],
          data: {
            'code': 0,
            'data': {
              'list': [
                {'id': 1, 'title': '旧榜作品', 'rank_metric': 900},
              ],
            },
          },
        ),
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('旧榜作品'), findsNothing);
    expect(find.text('新榜作品'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
