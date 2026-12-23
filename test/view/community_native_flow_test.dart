import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/community/community_composer_page.dart';
import 'package:book/view/community/community_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
    await PlatformSession.save(
      token: 'reader-token',
      user: PlatformUser(ucode: 701),
    );
  });

  testWidgets(
    'JSON pin rows, featured card, native profile, like and composer',
    (tester) async {
      final requests = <RequestOptions>[];
      final api = _testApi((request) {
        requests.add(request);
        switch (request.queryParameters['r']) {
          case 'club/feed':
            return {
              'items': [
                _topic(18, '普通精华帖', featured: true),
                _topic(27, '置顶公告标题', pinned: true),
              ],
            };
          case 'user/public-profile':
            return {
              'ucode': 902,
              'nickname': '原生主页昵称',
              'badges': ['书迷'],
            };
          case 'club/like':
            return {'liked': true, 'like_count': 3};
          case 'shelf/sync':
            return {'account_id': 701, 'list': []};
          default:
            throw StateError('unexpected ${request.uri}');
        }
      });

      await tester.pumpWidget(MaterialApp(home: CommunityPage(api: api)));
      await tester.pumpAndSettle();
      expect(find.text('置顶'), findsOneWidget);
      expect(find.text('精华'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('置顶公告标题')).dy,
        lessThan(tester.getTopLeft(find.text('普通精华帖')).dy),
      );

      await tester.tap(find.text('帖子作者'));
      await tester.pumpAndSettle();
      expect(find.text('书友主页'), findsOneWidget);
      expect(find.text('原生主页昵称'), findsOneWidget);
      final profileRequest = requests.last;
      expect(profileRequest.queryParameters, {
        'r': 'user/public-profile',
        'ucode': 902,
      });
      expect(profileRequest.headers['Authorization'], isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, '赞'));
      await tester.pumpAndSettle();
      expect(find.text('赞 3'), findsOneWidget);
      expect(requests.last.data, containsPair('liked', true));
      expect(requests.last.data, containsPair('target_id', 18));

      await tester.tap(find.text('发帖'));
      await tester.pumpAndSettle();
      expect(find.byType(CommunityComposerPage), findsOneWidget);
      expect(find.text('站内搜索'), findsOneWidget);
      final shelfRequest = requests.singleWhere(
        (request) => request.queryParameters['r'] == 'shelf/sync',
      );
      expect(shelfRequest.method, 'GET');
      expect(shelfRequest.queryParameters['account_id'], 701);
      expect(shelfRequest.headers['Authorization'], 'Bearer reader-token');
    },
  );

  testWidgets(
    'thread loads reply and repost cursors and appends native response',
    (tester) async {
      tester.view.physicalSize = const Size(440, 1380);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final requests = <RequestOptions>[];
      final api = _testApi((request) {
        requests.add(request);
        switch (request.queryParameters['r']) {
          case 'club/topic':
            final moreReplies = request.queryParameters['after'] != null;
            final moreReposts = request.queryParameters['repost_after'] != null;
            return {
              'topic': _topic(18, '帖子主题'),
              'replies': [
                moreReplies ? _reply(22, '后续回复') : _reply(21, '首条回复'),
              ],
              'reposts': [
                moreReposts ? _reply(33, '后续转发') : _reply(32, '首条转发'),
              ],
              'next_reply': moreReplies ? null : 21,
              'next_repost': moreReposts ? null : 32,
            };
          case 'club/reply':
            return {'reply': _reply(25, '原生回复正文')};
          default:
            throw StateError('unexpected ${request.uri}');
        }
      });

      await tester.pumpWidget(
        MaterialApp(home: CommunityTopicPage(topicId: 18, api: api)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('加载更多回复'));
      await tester.pumpAndSettle();
      expect(requests.last.queryParameters['after'], 21);
      expect(find.text('首条回复'), findsOneWidget);
      expect(find.text('后续回复'), findsOneWidget);

      await tester.ensureVisible(find.text('加载更多转发'));
      await tester.tap(find.text('加载更多转发'));
      await tester.pumpAndSettle();
      expect(requests.last.queryParameters['repost_after'], 32);
      expect(find.text('首条转发'), findsOneWidget);
      expect(find.text('后续转发'), findsOneWidget);

      await tester.ensureVisible(find.widgetWithText(TextButton, '评论'));
      await tester.tap(find.widgetWithText(TextButton, '评论'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '原生回复正文');
      await tester.tap(find.text('发布回复'));
      await tester.pumpAndSettle();
      expect(requests.last.queryParameters['r'], 'club/reply');
      expect(requests.last.data, containsPair('body', '原生回复正文'));
      expect(find.text('原生回复正文'), findsOneWidget);
      expect(find.text('首条回复'), findsOneWidget);
    },
  );

  testWidgets('only the author can confirm deletion from the feed menu', (
    tester,
  ) async {
    final requests = <RequestOptions>[];
    final api = _testApi((request) {
      requests.add(request);
      return switch (request.queryParameters['r']) {
        'club/feed' => {
          'items': [
            _topic(27, '我的置顶帖子', pinned: true, userCode: 701, version: 6),
            _topic(18, '别人的帖子', version: 4),
          ],
        },
        'club/delete' => {'topic_id': 27, 'deleted': true},
        _ => throw StateError('unexpected ${request.uri}'),
      };
    });
    await tester.pumpWidget(MaterialApp(home: CommunityPage(api: api)));
    await tester.pumpAndSettle();

    await _tapAndSettle(tester, _feedMenu(18));
    expect(find.text('复制帖子链接'), findsOneWidget);
    expect(find.text('删除帖子'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await _tapAndSettle(tester, _feedMenu(27));
    await _tapAndSettle(tester, find.text('删除帖子'));
    expect(find.text('删除这篇帖子？'), findsOneWidget);
    await _tapAndSettle(tester, find.text('取消'));
    expect(requests, hasLength(1));
    expect(find.text('我的置顶帖子'), findsOneWidget);

    await _tapAndSettle(tester, _feedMenu(27));
    await _tapAndSettle(tester, find.text('删除帖子'));
    await _tapAndSettle(tester, find.text('确认删除'));
    expect(requests.last.queryParameters['r'], 'club/delete');
    expect(requests.last.data, {'topic_id': 27, 'version': 6});
    expect(requests.last.headers['Authorization'], 'Bearer reader-token');
    expect(find.text('我的置顶帖子'), findsNothing);
    expect(find.text('别人的帖子'), findsOneWidget);

    // A cached response must not resurrect the post just deleted in this app.
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    await refresh;
    expect(find.text('我的置顶帖子'), findsNothing);
    expect(find.text('别人的帖子'), findsOneWidget);
  });

  testWidgets('deleting in detail closes it and updates the underlying feed', (
    tester,
  ) async {
    final owned = _topic(21, '我的详情帖子', userCode: 701, version: 3);
    final api = _testApi(
      (request) => switch (request.queryParameters['r']) {
        'club/feed' => {
          'items': [owned],
        },
        'club/topic' => {'topic': owned},
        'club/delete' => {'topic_id': 21, 'deleted': true},
        _ => throw StateError('unexpected ${request.uri}'),
      },
    );
    await tester.pumpWidget(MaterialApp(home: CommunityPage(api: api)));
    await tester.pumpAndSettle();
    await _tapAndSettle(tester, find.text('我的详情帖子'));
    expect(find.byType(CommunityTopicPage), findsOneWidget);
    final menu = find.byKey(const ValueKey('club-detail-topic-menu-21'));
    expect(
      find.descendant(of: find.byType(AppBar), matching: menu),
      findsOneWidget,
    );
    await _tapAndSettle(tester, menu);
    await _tapAndSettle(tester, find.text('删除帖子'));
    await _tapAndSettle(tester, find.text('确认删除'));
    expect(find.byType(CommunityTopicPage), findsNothing);
    expect(find.text('我的详情帖子'), findsNothing);
    expect(find.text('这里还没有帖子'), findsOneWidget);
  });

  testWidgets('a conflict preserves the post and reloads its new version', (
    tester,
  ) async {
    var version = 2;
    final deletes = <Object?>[];
    final api = _testEnvelopeApi((request) {
      if (request.queryParameters['r'] == 'club/feed') {
        return {
          'code': 0,
          'data': {
            'items': [_topic(21, '可能被更新的帖子', userCode: 701, version: version)],
          },
        };
      }
      deletes.add(request.data);
      if (version == 2) {
        version = 3;
        return {'code': 409, 'msg': '内容已被更新，请刷新后重试'};
      }
      return {
        'code': 0,
        'data': {'topic_id': 21, 'deleted': true},
      };
    });
    await tester.pumpWidget(MaterialApp(home: CommunityPage(api: api)));
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 2; attempt++) {
      await _tapAndSettle(tester, _feedMenu(21));
      await _tapAndSettle(tester, find.text('删除帖子'));
      await _tapAndSettle(tester, find.text('确认删除'));
      if (attempt == 0) {
        expect(find.text('可能被更新的帖子'), findsOneWidget);
        expect(find.text('内容已被更新，请刷新后重试'), findsOneWidget);
      }
    }
    expect(deletes, [
      {'topic_id': 21, 'version': 2},
      {'topic_id': 21, 'version': 3},
    ]);
    expect(find.text('可能被更新的帖子'), findsNothing);
  });

  testWidgets('switching accounts during confirmation never sends the delete', (
    tester,
  ) async {
    final requests = <RequestOptions>[];
    final api = _testApi((request) {
      requests.add(request);
      return {
        'items': [_topic(21, '切换账号前的帖子', userCode: 701, version: 3)],
      };
    });
    await tester.pumpWidget(MaterialApp(home: CommunityPage(api: api)));
    await tester.pumpAndSettle();
    await _tapAndSettle(tester, _feedMenu(21));
    await _tapAndSettle(tester, find.text('删除帖子'));
    await PlatformSession.save(
      token: 'new-token',
      user: PlatformUser(ucode: 702),
    );
    await tester.pumpAndSettle();
    await _tapAndSettle(tester, find.text('确认删除'));
    expect(requests.map((option) => option.queryParameters['r']), [
      'club/feed',
      'club/feed',
    ]);
    expect(requests.last.headers['Authorization'], 'Bearer new-token');
    expect(find.text('切换账号前的帖子'), findsOneWidget);
    await _tapAndSettle(tester, _feedMenu(21));
    expect(find.text('删除帖子'), findsNothing);
  });
}

Finder _feedMenu(int id) => find.byKey(ValueKey('club-feed-topic-menu-$id'));

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Map<String, dynamic> _topic(
  int id,
  String title, {
  bool pinned = false,
  bool featured = false,
  int userCode = 902,
  int? version,
}) => {
  'id': id,
  'author_id': 6,
  'ucode': userCode,
  'nickname': '帖子作者',
  'title': title,
  'body': '帖子正文',
  'is_pinned': pinned,
  'is_featured': featured,
  if (version != null) ...{'can_delete': true, 'version': version},
};

Map<String, dynamic> _reply(int id, String body) => {
  'id': id,
  'topic_id': 18,
  'body': body,
  'nickname': '回复作者 $id',
};

PlatformApi _testApi(Map<String, dynamic> Function(RequestOptions) payload) =>
    _testEnvelopeApi((request) => {'code': 0, 'data': payload(request)});

PlatformApi _testEnvelopeApi(
  Map<String, dynamic> Function(RequestOptions) payload,
) => PlatformApi(
  dio: Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(requestOptions: options, data: payload(options)),
        ),
      ),
    ),
);
