import 'dart:async';

import 'package:book/common/pic_widget.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_club_wap.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/view/community/community_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  test('club feed and topic payloads parse public API fields', () {
    final feed = PlatformClubFeedPage.fromJson({
      'type': 'recommendation',
      'next': '2026-12-21 12:00:00.000000~18',
      'items': [
        {
          'id': 18,
          'author_id': 7,
          'nickname': '书友A',
          'headpic': '/uploads/avatar/a.png',
          'type': 'recommendation',
          'title': '最近读到一本好书',
          'body': '值得一看',
          'created_at': '2026-12-21 11:59:00',
          'updated_at': '2026-12-21 11:59:00',
          'like_count': 3,
          'liked': true,
          'books': [
            {
              'id': 99,
              'title': '测试小说',
              'author': '作者',
              'cover': 'https://example.com/cover.jpg',
              'available': true,
            },
            {'id': 100, 'title': '已下架', 'available': false},
          ],
        },
      ],
    });

    expect(feed.type, 'recommendation');
    expect(feed.next, '2026-12-21 12:00:00.000000~18');
    expect(feed.items, hasLength(1));
    final topic = feed.items.single;
    expect(topic.author.id, 7);
    expect(topic.author.nickname, '书友A');
    expect(topic.author.avatar, '/uploads/avatar/a.png');
    expect(topic.likeCount, 3);
    expect(topic.liked, isTrue);
    expect(topic.books.first.cover, 'https://example.com/cover.jpg');
    expect(topic.books.last.available, isFalse);

    final detail = PlatformClubTopicPage.fromJson({
      'topic': {'id': 18, 'title': '主题', 'type': 'discussion'},
      'replies': [
        {
          'id': 21,
          'topic_id': 18,
          'nickname': '回复者',
          'body': '同感',
          'created_at': '2026-12-21 12:01:00',
          'like_count': 1,
        },
      ],
      'reposts': [
        {
          'id': 22,
          'topic_id': 18,
          'repost_id': 22,
          'body': '转发',
          'created_at': '2026-12-21 12:02:00',
        },
      ],
      'next_reply': 21,
      'next_repost': null,
    });

    expect(detail.topic.id, 18);
    expect(detail.replies.single.author.nickname, '回复者');
    expect(detail.replies.single.likeCount, 1);
    expect(detail.reposts.single.repostId, 22);
    expect(detail.nextReply, 21);
    expect(detail.nextRepost, isNull);
  });

  test('club book cover aliases resolve relative and protocol URLs', () {
    final relative = PlatformClubBook.fromJson({
      'cover': '',
      'cover_url': '/uploads/books/relative.jpg?size=small&amp;v=2',
    });
    final ico = PlatformClubBook.fromJson({
      'cover': ' ',
      'ico': '//cdn.example.com/books/ico.jpg',
    });
    final empty = PlatformClubBook.fromJson({'cover': '', 'ico': null});

    expect(
      relative.cover,
      '${PlatformConfig.webBase}/uploads/books/relative.jpg?size=small&v=2',
    );
    expect(ico.cover, 'https://cdn.example.com/books/ico.jpg');
    expect(empty.cover, isEmpty);
    expect(PicWidget.normalizeUrl('uploads/books/direct.jpg'), isEmpty);
    expect(
      PicWidget.normalizeUrl(
        'uploads/books/direct.jpg',
        baseUrl: PlatformConfig.webBase,
      ),
      '${PlatformConfig.webBase}/uploads/books/direct.jpg',
    );
    expect(PicWidget.normalizeUrl(''), isEmpty);
  });

  test(
    'club API sends filter and cursor without leaking detail nulls',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              final route = options.queryParameters['r'];
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {
                    'code': 0,
                    'msg': 'ok',
                    'data': route == 'club/feed'
                        ? {'type': 'discussion', 'items': [], 'next': null}
                        : {
                            'topic': {'id': 18, 'title': '主题'},
                            'replies': [],
                            'reposts': [],
                            'next_reply': null,
                            'next_repost': null,
                          },
                  },
                ),
              );
            },
          ),
        );
      final api = PlatformApi(dio: dio);

      await api.clubFeed(
        type: 'discussion',
        cursor: '2026-12-21 12:00:00.000000~18',
      );
      await api.clubTopic(18);

      expect(requests[0].queryParameters, {
        'r': 'club/feed',
        'type': 'discussion',
        'cursor': '2026-12-21 12:00:00.000000~18',
      });
      expect(requests[1].queryParameters, {'r': 'club/topic', 'id': 18});
    },
  );

  test('WAP parser maps public feed cards and pagination cursor', () {
    final page = PlatformClubWapParser().parseFeed('''
      <nav class="club-category-bar">
        <a class="club-category-pill is-active">推荐</a>
      </nav>
      <div class="club-topic-list">
        <article class="club-topic-card">
          <div class="club-byline">
            <a class="club-byline-name">书友甲</a>
            <time datetime="2026-12-21T12:00:00">2026-12-21 12:00</time>
          </div>
          <a class="club-more-link" href="/club/t/18/"></a>
          <span class="club-tag club-tag--rec">推书</span>
          <h3><a href="/club/t/18/">一本好书</a></h3>
          <a class="club-feed-body" href="/club/t/18/">值得一看</a>
          <ul class="club-book-grid">
            <li><a class="club-book-card" href="/?pbcode/contents/67/99.html">
              <span class="club-cover"><img src="/cover.jpg"></span>
              <span class="club-book-label"><strong>测试书</strong><small>作者甲 · 站内作品</small></span>
            </a></li>
          </ul>
        </article>
      </div>
      <nav class="club-page-nav"><a rel="next" href="/club/?cursor=2026-12-21%2012%3A00%3A00.000000~18">下一页</a></nav>
    ''');

    expect(page.items.single.id, 18);
    expect(page.items.single.type, 'recommendation');
    expect(page.items.single.author.nickname, '书友甲');
    expect(page.items.single.books.single.id, 99);
    expect(
      page.items.single.books.single.cover,
      'https://shbook.top/cover.jpg',
    );
    expect(page.next, '2026-12-21 12:00:00.000000~18');
  });

  test('club feed falls back to WAP when the App route is missing', () async {
    final requests = <RequestOptions>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            if (options.queryParameters['r'] == 'club/feed') {
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {'code': 404, 'msg': '接口不存在', 'data': null},
                ),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                data: '<div class="club-topic-list"></div>',
              ),
            );
          },
        ),
      );

    final page = await PlatformApi(dio: dio).clubFeed();
    expect(page.items, isEmpty);
    expect(requests, hasLength(2));
    expect(requests[1].uri.path, '/club/');
  });

  testWidgets('community ignores stale filter results and resets to all', (
    tester,
  ) async {
    final api = _PendingClubApi();
    await tester.pumpWidget(MaterialApp(home: CommunityPage(api: api)));
    await tester.pump();
    expect(api.requests, hasLength(1));

    await tester.tap(find.text('讨论'));
    await tester.pump();
    expect(api.requests, hasLength(2));
    expect(api.requests[1].type, 'discussion');

    api.requests[0].completer.complete(_feedWithTitle('旧请求'));
    await tester.pump();
    expect(find.text('旧请求'), findsNothing);

    api.requests[1].completer.complete(_feedWithTitle('讨论内容'));
    await tester.pump();
    expect(find.text('讨论内容'), findsOneWidget);

    await tester.tap(find.text('推荐'));
    await tester.pump();
    expect(api.requests, hasLength(3));
    expect(api.requests[2].type, isNull);

    api.requests[2].completer.complete(_feedWithTitle('全部内容'));
    await tester.pump();
    expect(find.text('全部内容'), findsOneWidget);
  });

  testWidgets('community shows a placeholder for books without covers', (
    tester,
  ) async {
    final api = _PendingClubApi();
    await tester.pumpWidget(MaterialApp(home: CommunityPage(api: api)));
    await tester.pump();

    api.requests.single.completer.complete(
      PlatformClubFeedPage(
        items: [
          PlatformClubTopic(
            id: 1,
            title: '带空封面的推荐',
            type: 'recommendation',
            books: [PlatformClubBook(id: 2, title: '封面暂缺')],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('封面暂缺'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.book), findsOneWidget);
  });
}

PlatformClubFeedPage _feedWithTitle(String title) =>
    PlatformClubFeedPage(items: [PlatformClubTopic(id: 1, title: title)]);

typedef _ClubFeedRequest = ({
  String? type,
  String? cursor,
  Completer<PlatformClubFeedPage> completer,
});

class _PendingClubApi extends PlatformApi {
  _PendingClubApi() : super(dio: Dio());

  final requests = <_ClubFeedRequest>[];

  @override
  Future<PlatformClubFeedPage> clubFeed({String? type, String? cursor}) {
    final request = (
      type: type,
      cursor: cursor,
      completer: Completer<PlatformClubFeedPage>(),
    );
    requests.add(request);
    return request.completer.future;
  }
}
