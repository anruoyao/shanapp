import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_paragraph_comments.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/book/paragraph_comment_sheet.dart';
import 'package:book/view/person/login_page.dart';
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
  setUp(PlatformSession.clear);

  testWidgets('keeps drafts, retries sending, and syncs the count on delete', (
    tester,
  ) async {
    _viewport(tester, const Size(393, 852));
    await SpUtil.putString(PrefsKeys.platformToken, 'fixture');
    final requests = <RequestOptions>[];
    final counts = <int>[];
    var rejectNextPost = true;
    final api = _fixture((request) {
      requests.add(request);
      if (request.method == 'GET') {
        return _ok({
          'list': [_existing],
          'total': 1,
        });
      }
      final body = request.data as Map;
      if (body['action'] == 'delete') return _ok(null);
      if (rejectNextPost) {
        rejectNextPost = false;
        return {'code': 429, 'msg': '请稍后再试，避免重复发表'};
      }
      return _ok({
        ..._existing,
        'id': 12,
        'author': '读者甲',
        'is_mine': true,
        'text': body['text'],
      });
    });
    await _openSheet(tester, api, onCountChanged: counts.add);

    expect(find.text('1 条段评'), findsOneWidget);
    expect(find.text(_quote), findsOneWidget);
    expect(find.text('读者乙'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const AssetImage('images/fu.png'),
      ),
      findsOneWidget,
    );
    expect(find.text('2020年5月17日'), findsOneWidget);
    expect(find.byTooltip('段评操作'), findsOneWidget);

    await tester.tap(find.text('写段评…'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '发送'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField), '补充一句评论');
    await tester.tap(find.byTooltip('收起编辑器'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('写段评…'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '补充一句评论',
    );

    tester.view.viewInsets = const FakeViewPadding(bottom: 335);
    await tester.pumpAndSettle();
    expect(tester.getBottomRight(find.text('发送')).dy, lessThan(852 - 335));
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('请稍后再试，避免重复发表'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '补充一句评论',
    );
    await tester.tap(find.byTooltip('添加表情'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😊'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    expect(find.text('2 条段评'), findsOneWidget);
    expect(find.text('补充一句评论😊'), findsOneWidget);
    expect(find.text('我'), findsOneWidget);
    expect(requests.last.data['text'], '补充一句评论😊');
    expect(counts, [1, 2]);

    final ownMenu = find.byTooltip('段评操作').first;
    await tester.tap(ownMenu);
    await tester.pumpAndSettle();
    expect(find.text('举报段评'), findsNothing);
    await tester.tap(find.text('删除这条段评'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(counts, [1, 2]);
    await tester.tap(ownMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这条段评'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(requests.last.data, containsPair('comment_id', 12));
    expect(requests.last.data, containsPair('action', 'delete'));
    expect(counts, [1, 2, 1]);
    expect(find.text('补充一句评论😊'), findsNothing);
    expect(find.text('1 条段评'), findsOneWidget);
  });

  testWidgets('reports another reader’s comment without changing its count', (
    tester,
  ) async {
    _viewport(tester, const Size(360, 700));
    await PlatformSession.save(
      token: 'report-fixture',
      user: PlatformUser(ucode: 7),
    );
    final counts = <int>[];
    final posts = <Map>[];
    final api = _fixture((request) {
      if (request.method == 'GET') {
        return _ok({
          'list': [_existing],
          'total': 1,
        });
      }
      expect(request.headers['Authorization'], 'Bearer report-fixture');
      posts.add(request.data as Map);
      return posts.length == 1
          ? {'code': 503, 'msg': '段评举报暂不可用'}
          : _ok({'already_reported': true});
    });
    await _openSheet(tester, api, onCountChanged: counts.add);
    expect(tester.getCenter(find.byTooltip('段评操作')).dx, greaterThan(280));

    Future<void> openReport() async {
      await tester.tap(find.byTooltip('段评操作'));
      await tester.pumpAndSettle();
      expect(find.text('删除这条段评'), findsNothing);
      await tester.tap(find.text('举报段评'));
      await tester.pumpAndSettle();
    }

    await openReport();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '提交举报'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(posts, isEmpty);

    for (final expected in ['段评举报暂不可用', '你已举报过这条段评']) {
      await openReport();
      await tester.tap(find.text('辱骂或骚扰'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('提交举报'));
      await tester.pumpAndSettle();
      expect(find.text(expected), findsOneWidget);
    }
    expect(posts, [
      for (var i = 0; i < 2; i++)
        {
          'chapter_id': 123,
          'paragraph': 3,
          'hash': 'hash',
          'action': 'report',
          'comment_id': 11,
          'reason': 'abuse',
        },
    ]);
    expect(counts, [1]);
    expect(find.text('这一段写得很好。'), findsOneWidget);
    await tester.tap(find.byTooltip('段评操作'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PopupMenuItem<dynamic>>(
            find.ancestor(
              of: find.text('已举报'),
              matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
            ),
          )
          .enabled,
      isFalse,
    );
  });

  testWidgets('asks a guest to sign in before reporting', (tester) async {
    _viewport(tester, const Size(360, 740));
    final api = _fixture((request) {
      expect(request.method, 'GET');
      return _ok({
        'list': [_existing],
        'total': 1,
      });
    });
    await _openSheet(tester, api);
    await tester.tap(find.byTooltip('段评操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('举报段评'));
    await tester.pumpAndSettle();
    expect(find.byType(Login), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 条段评'), findsOneWidget);
    expect(find.text('选择举报原因'), findsNothing);
  });

  testWidgets(
    'uses list totals during paging and refreshes stale chapter text',
    (tester) async {
      _viewport(tester, const Size(1024, 800));
      final counts = <int>[];
      var stale = false;
      var refreshed = false;
      final api = _fixture((request) {
        if (request.queryParameters['before'] != null) {
          expect(request.queryParameters['before'], 11);
          return {'code': 409, 'msg': '段落已变化'};
        }
        return _ok({
          'list': [_existing],
          'total': 23,
          'next_before': 11,
        });
      });
      await _openSheet(
        tester,
        api,
        onCountChanged: counts.add,
        onStale: () => stale = true,
        onRefreshChapter: () async => refreshed = true,
      );
      expect(find.text('23 条段评'), findsOneWidget);
      expect(find.text('登录后写段评'), findsOneWidget);
      expect(counts, [23]);
      await tester.tap(find.text('加载更多段评'));
      await tester.pumpAndSettle();
      expect(stale, isTrue);
      expect(find.text(publishedParagraphMismatch), findsOneWidget);
      expect(find.text('读者乙'), findsNothing);
      await tester.tap(find.text('刷新正文'));
      await tester.pumpAndSettle();
      expect(refreshed, isTrue);
      expect(find.byType(ParagraphCommentSheet), findsNothing);
    },
  );

  testWidgets(
    'shows an actionable empty state after a failed load is retried',
    (tester) async {
      _viewport(tester, const Size(360, 700));
      var first = true;
      final api = _fixture((_) {
        if (first) {
          first = false;
          return {'code': 503, 'msg': '请稍后重试'};
        }
        return _ok({'list': [], 'total': 0});
      });
      await _openSheet(tester, api);
      expect(find.text('请稍后重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('0 条段评'), findsOneWidget);
      expect(find.text('这段还没有评论'), findsOneWidget);
      expect(find.text('登录后写段评'), findsOneWidget);
    },
  );
}

const _quote = '这是被评论的原文。';
const _existing = {
  'id': 11,
  'author': '读者乙',
  'text': '这一段写得很好。',
  'created_at': '2020-05-17 18:24:46',
};

Map<String, Object?> _ok(Object? data) => {'code': 0, 'data': data};

PlatformApi _fixture(Map<String, Object?> Function(RequestOptions) response) =>
    PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) => handler.resolve(
              Response(requestOptions: request, data: response(request)),
            ),
          ),
        ),
    );

void _viewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);
}

Future<void> _openSheet(
  WidgetTester tester,
  PlatformApi api, {
  ValueChanged<int>? onCountChanged,
  VoidCallback? onStale,
  Future<void> Function()? onRefreshChapter,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => FractionallySizedBox(
                  heightFactor: 0.82,
                  child: ParagraphCommentSheet(
                    api: api,
                    chapterId: 123,
                    quote: _quote,
                    resolveParagraph: () async =>
                        const PlatformParagraph(3, 'hash', 90),
                    onCountChanged: onCountChanged ?? (_) {},
                    onStale: onStale ?? () {},
                    onRefreshChapter: onRefreshChapter,
                  ),
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开'));
  await tester.pumpAndSettle();
}
