import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/book/book_review_section.dart';
import 'package:book/view/person/login_page.dart';
import 'package:book/view/person/public_user_profile_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/book_review_fixtures.dart';

PlatformApi _api(Map<String, Object?> Function(RequestOptions) respond) =>
    PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response(requestOptions: options, data: respond(options)),
            ),
          ),
        ),
    );

Map<String, Object?> _ok(Map<String, Object?> data) => {
  'code': 0,
  'data': data,
};

Future<void> _pumpSection(WidgetTester tester, PlatformApi api) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BookReviewSection(api: api, bookId: 72, bookTitle: '山海故事'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  tearDown(PlatformSession.clear);

  testWidgets(
    'horizontal cards link to native review list, thread and author',
    (tester) async {
      final listPages = <int>[];
      final replyPages = <int>[];
      final reviews = [
        bookReviewRow(replyCount: 23, latestReply: '最新一条'),
        bookReviewRow(id: 90, text: '第二位书友'),
      ];
      final api = _api((request) {
        final route = request.queryParameters['r'];
        final page = request.queryParameters['page'] as int? ?? 1;
        if (route == 'book/reviews') {
          listPages.add(page);
          return _ok(
            bookReviewPage(
              page: page,
              total: 22,
              publicCount: 22,
              nextPage: page == 1 ? 2 : null,
              list: page == 1
                  ? reviews
                  : [bookReviewRow(id: 89, text: '下一页书评')],
            ),
          );
        }
        if (route == 'book/reviews/detail') {
          expectSync(request.queryParameters['review_id'], 91);
          replyPages.add(page);
          return _ok(
            bookReviewPage(
              page: page,
              total: 23,
              publicCount: 23,
              nextPage: page == 1 ? 2 : null,
              review: reviews[0],
              list: [
                bookReviewRow(
                  id: 22 - page,
                  author: '作者回应',
                  text: page == 1 ? '感谢支持。' : '下一页回复',
                ),
              ],
            ),
          );
        }
        expect(route, 'user/public-profile');
        expectSync(request.queryParameters['ucode'], 701);
        return _ok({'ucode': 701, 'nickname': '公开书友主页'});
      });
      await _pumpSection(tester, api);
      expect(find.text('书评（22）'), findsOneWidget);
      expect(find.text('回复：最新一条'), findsOneWidget);
      expect(
        tester
            .widgetList<ListView>(find.byType(ListView))
            .any((list) => list.scrollDirection == Axis.horizontal),
        isTrue,
      );

      await tester.tap(find.byIcon(Icons.person_outline_rounded).first);
      await tester.pumpAndSettle();
      expect(find.byType(PublicUserProfilePage), findsOneWidget);
      expect(find.text('公开书友主页'), findsOneWidget);
      expect(replyPages, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('故事节奏很好，期待后续。'));
      await tester.pumpAndSettle();
      expect(find.text('书评详情'), findsOneWidget);
      expect(find.text('全部回复（23）'), findsOneWidget);
      expect(find.text('感谢支持。'), findsOneWidget);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(replyPages, [1, 2]);
      expect(find.text('下一页回复'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('查看全部'));
      await tester.pumpAndSettle();
      expect(find.text('山海故事'), findsOneWidget);
      expect(find.text('全部书评（22）'), findsOneWidget);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(listPages, [1, 1, 2]);
      expect(find.text('下一页书评'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'native composer retains failed draft, shows pending or posted receipt, and quotes replies',
    (tester) async {
      await PlatformSession.save(
        token: 'writer',
        user: PlatformUser(ucode: 701),
      );
      final writes = <Map<String, dynamic>>[];
      var submittedReview = false;
      var submittedReply = false;
      final review = bookReviewRow();
      final api = _api((request) {
        final thread = request.queryParameters['r'] == 'book/reviews/detail';
        final own = request.headers['Authorization'] == 'Bearer writer';
        if (request.method == 'POST') {
          expect(own, isTrue);
          writes.add(Map<String, dynamic>.from(request.data as Map));
          if (thread) {
            submittedReply = true;
            return _ok({'id': 23, 'review_id': 91, 'is_public': true});
          }
          if (writes.length == 1) return {'code': 429, 'msg': '提交过于频繁，请稍后再试'};
          submittedReview = true;
          return _ok({'id': 92, 'book_id': 72, 'is_public': false});
        }
        if (thread) {
          return _ok(
            bookReviewPage(
              review: review,
              list: [
                if (submittedReply)
                  bookReviewRow(
                    id: 23,
                    text: '同感！',
                    quote: {'author': '乙书友', 'text': '感谢支持。'},
                  ),
                bookReviewRow(id: 22, author: '乙书友', text: '感谢支持。'),
              ],
            ),
          );
        }
        return _ok(
          bookReviewPage(
            publicCount: 1,
            list: [
              review,
              if (submittedReview && own)
                bookReviewRow(id: 92, text: '长评内容', isPublic: false),
            ],
          ),
        );
      });
      await _pumpSection(tester, api);
      await tester.tap(find.text('写书评'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '发表'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), '长评内容');
      await tester.pump();
      await tester.tap(find.text('发表'));
      await tester.pumpAndSettle();
      expect(find.text('提交过于频繁，请稍后再试'), findsOneWidget);
      expect(find.text('长评内容'), findsOneWidget);
      await tester.tap(find.text('发表'));
      await tester.pumpAndSettle();
      expect(writes[1], {'book_id': 72, 'text': '长评内容'});
      expect(find.text('已提交，审核通过后公开'), findsOneWidget);
      expect(find.text('书评（1）'), findsOneWidget);
      expect(find.text('未公开 · 仅自己可见'), findsOneWidget);

      await tester.tap(find.text('故事节奏很好，期待后续。'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('回复'));
      await tester.pumpAndSettle();
      expect(find.text('回复 乙书友'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '同感！');
      await tester.pump();
      await tester.tap(find.text('发表'));
      await tester.pumpAndSettle();
      expect(writes[2], {'review_id': 91, 'reply_id': 22, 'text': '同感！'});
      expect(find.text('@乙书友：感谢支持。'), findsOneWidget);
      expect(find.text('全部回复（2）'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'guest composer waits for native login and stops exposing own private reviews on logout',
    (tester) async {
      final api = _api((request) {
        final own = request.headers['Authorization'] == 'Bearer writer';
        if (request.queryParameters['r'] == 'book/reviews/detail') {
          return own
              ? _ok(
                  bookReviewPage(
                    review: bookReviewRow(
                      id: 92,
                      text: '只对自己可见的正文',
                      isPublic: false,
                    ),
                    writeBlock: '未公开的书评不能回复',
                  ),
                )
              : {'code': 404, 'msg': '书评不存在或未公开'};
        }
        expectSync(request.method, 'GET');
        return _ok(
          bookReviewPage(
            publicCount: 0,
            list: [
              if (own)
                bookReviewRow(id: 92, text: '只对自己可见的正文', isPublic: false),
            ],
          ),
        );
      });
      await _pumpSection(tester, api);
      expect(find.text('还没有书评，来分享你的阅读感受吧'), findsOneWidget);
      await tester.tap(find.text('写书评'));
      await tester.pumpAndSettle();
      expect(tester.widget<Login>(find.byType(Login)).returnToCaller, isTrue);
      expect(find.text('发表'), findsNothing);
      await PlatformSession.save(
        token: 'writer',
        user: PlatformUser(ucode: 701),
      );
      tester.state<NavigatorState>(find.byType(Navigator)).pop(true);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('只对自己可见的正文'));
      await tester.pumpAndSettle();
      expect(find.text('书评详情'), findsOneWidget);
      expect(find.text('只对自己可见的正文'), findsOneWidget);
      expect(find.text('未公开的书评不能回复'), findsOneWidget);
      expect(find.text('写回复'), findsNothing);

      await PlatformSession.clear();
      await tester.pumpAndSettle();
      expect(find.text('只对自己可见的正文'), findsNothing);
      expect(find.text('书评不存在或未公开'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('只对自己可见的正文'), findsNothing);
      expect(find.text('还没有书评，来分享你的阅读感受吧'), findsOneWidget);
    },
  );

  testWidgets(
    'failed read can retry, and a server write block is visible without a composer',
    (tester) async {
      var requests = 0;
      final api = _api(
        (_) => ++requests == 1
            ? {'code': 503, 'msg': '书评暂不可用'}
            : _ok(bookReviewPage(writeBlock: '站点已关闭书评发布')),
      );
      await _pumpSection(tester, api);
      expect(find.text('书评暂不可用'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('还没有书评，来分享你的阅读感受吧'), findsOneWidget);
      expect(find.text('站点已关闭书评发布'), findsOneWidget);
      expect(find.text('写书评'), findsNothing);
    },
  );

  testWidgets(
    'required captcha stays native and keeps draft when a new image is needed',
    (tester) async {
      var fetched = 0;
      var posted = 0;
      const newId = '1123456789abcdef0123456789abcdef';
      await PlatformSession.save(
        token: 'writer',
        user: PlatformUser(ucode: 701),
      );
      final api = _api((request) {
        final route = request.queryParameters['r'];
        if (route == 'book/reviews/captcha') {
          expectSync(request.data, {'book_id': 72});
          return _ok(
            bookReviewCaptcha(id: ++fetched == 1 ? bookReviewCaptchaId : newId),
          );
        }
        if (request.method == 'POST') {
          expectSync(request.data, {
            'book_id': 72,
            'text': '保留的草稿',
            'captcha_id': posted == 0 ? bookReviewCaptchaId : newId,
            'captcha_code': posted == 0 ? 'WRONG' : 'CB548',
          });
          return ++posted == 1
              ? {'code': 460, 'msg': '验证码不正确，请更换图片'}
              : _ok({'book_id': 72, 'id': 95, 'is_public': true});
        }
        return _ok(bookReviewPage(captchaRequired: true));
      });
      await _pumpSection(tester, api);
      await tester.tap(find.text('写书评'));
      await tester.pumpAndSettle();
      expect(fetched, 1);
      expect(find.bySemanticsLabel('图片验证码'), findsWidgets);
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.first, '保留的草稿');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '发表'))
            .onPressed,
        isNull,
      );
      await tester.enterText(fields.last, 'WRONG');
      await tester.pump();
      await tester.tap(find.text('发表'));
      await tester.pumpAndSettle();
      expect(find.text('验证码不正确，请更换图片'), findsOneWidget);
      expect(find.text('保留的草稿'), findsOneWidget);
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();
      expect(fetched, 2);
      await tester.enterText(fields.last, 'CB548');
      await tester.pump();
      await tester.tap(find.text('发表'));
      await tester.pumpAndSettle();
      expect(posted, 2);
      expect(find.text('书评已发布'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
