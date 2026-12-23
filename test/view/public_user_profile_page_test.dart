import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:book/event/event.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_public_profile.dart';
import 'package:book/view/community/community_page.dart';
import 'package:book/view/person/public_user_profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Request = ({
  int code,
  int posts,
  int reviews,
  int paragraphs,
  int works,
});

class _ProfileApi extends PlatformApi {
  _ProfileApi(this.load);

  final Future<PlatformPublicProfile> Function(_Request) load;
  final requests = <_Request>[];
  int? openedTopic;

  @override
  Future<PlatformPublicProfile> publicProfile(
    int userCode, {
    int worksPage = 1,
    int postsPage = 1,
    int reviewsPage = 1,
    int paragraphsPage = 1,
  }) {
    final request = (
      code: userCode,
      posts: postsPage,
      works: worksPage,
      reviews: reviewsPage,
      paragraphs: paragraphsPage,
    );
    requests.add(request);
    return load(request);
  }

  @override
  Future<PlatformClubTopicPage> clubTopic(
    int topicId, {
    int? after,
    int? reply,
    int? repostAfter,
  }) async {
    openedTopic = topicId;
    return PlatformClubTopicPage(
      topic: PlatformClubTopic(id: topicId, title: '帖子详情内容'),
    );
  }
}

Widget _app(PlatformApi api, {int userCode = 66001}) => MaterialApp(
  home: PublicUserProfilePage(userCode: userCode, api: api),
);

void main() {
  testWidgets('loading, unavailable profile and retry are all native', (
    tester,
  ) async {
    final first = Completer<PlatformPublicProfile>();
    var count = 0;
    final api = _ProfileApi((_) {
      if (++count == 1) return first.future;
      return Future.value(
        const PlatformPublicProfile(userCode: 66001, nickname: '山海读者'),
      );
    });

    await tester.pumpWidget(_app(api));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    first.completeError(PlatformApiException(404, '未公开'));
    await tester.pumpAndSettle();
    expect(find.text('没有找到该书友的公开主页'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('山海读者'), findsOneWidget);
    expect(find.text('帖子 0'), findsOneWidget);
    expect(find.text('还没有公开发表的帖子'), findsOneWidget);
  });

  testWidgets('renders and pages each section, then opens the native topic', (
    tester,
  ) async {
    final api = _ProfileApi(
      (request) async => PlatformPublicProfile(
        userCode: request.code,
        nickname: '山海读者',
        badges: const ['阅读者'],
        author: const PlatformPublicAuthor(title: '笔锋', bio: '写故事的人'),
        posts: const PlatformPublicProfilePage<PlatformPublicPost>(
          total: 1,
          items: [
            PlatformPublicPost(
              id: 5,
              title: '推荐一个故事',
              createdAt: '2026-04-13 17:26:44',
              pinned: true,
              featured: true,
            ),
          ],
        ),
        reviews: PlatformPublicProfilePage<PlatformPublicReview>(
          page: request.reviews,
          total: 11,
          hasMore: request.reviews == 1,
          items: [
            PlatformPublicReview(
              id: 20,
              bookId: 7,
              bookTitle: '晨光',
              text: '第 ${request.reviews} 页书评',
            ),
          ],
        ),
        paragraphs: const PlatformPublicProfilePage<PlatformPublicParagraph>(
          total: 1,
          items: [
            PlatformPublicParagraph(
              chapterId: 75,
              paragraph: 2,
              chapterTitle: '第一章',
              bookId: 7,
              bookTitle: '晨光',
              text: '期待后续',
            ),
          ],
        ),
        works: const PlatformPublicProfilePage<PlatformPublicWork>(
          total: 1,
          items: [
            PlatformPublicWork(
              id: 7,
              title: '晨光',
              description: '公开作品简介',
              finished: true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    expect(find.text('山海读者'), findsOneWidget);
    expect(find.text('写故事的人'), findsOneWidget);
    expect(find.text('阅读者'), findsOneWidget);
    expect(find.text('笔锋'), findsOneWidget);
    expect(find.text('置顶'), findsOneWidget);
    expect(find.text('精华'), findsOneWidget);
    expect(find.text('2026年4月13日  17:26'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    final semantics = tester.ensureSemantics();
    try {
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('书评 11'))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
    } finally {
      semantics.dispose();
    }
    await tester.tap(find.text('书评 11'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 页书评'), findsOneWidget);
    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    expect(api.requests.last, (
      code: 66001,
      posts: 1,
      reviews: 2,
      paragraphs: 1,
      works: 1,
    ));
    expect(find.text('第 2 页书评'), findsOneWidget);
    await tester.tap(find.text('段评 1'));
    await tester.pumpAndSettle();
    expect(find.text('期待后续'), findsOneWidget);
    expect(find.textContaining('第一章 · 第 2 段'), findsOneWidget);
    await tester.tap(find.text('作品 1'));
    await tester.pumpAndSettle();
    expect(find.text('公开作品简介'), findsOneWidget);
    await tester.tap(find.text('帖子 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('推荐一个故事'));
    await tester.pumpAndSettle();
    expect(api.openedTopic, 5);
    expect(find.byType(CommunityTopicPage), findsOneWidget);
    expect(find.text('帖子详情内容'), findsOneWidget);
  });

  testWidgets(
    'deleted topics reconcile counts and ignore older page responses',
    (tester) async {
      final staleReviewPage = Completer<PlatformPublicProfile>();
      var requestNumber = 0;
      final api = _ProfileApi((request) {
        final call = ++requestNumber;
        if (request.reviews == 2) return staleReviewPage.future;
        final deleted = call >= 4;
        return Future.value(
          PlatformPublicProfile(
            userCode: request.code,
            nickname: '山海读者',
            posts: PlatformPublicProfilePage<PlatformPublicPost>(
              page: request.posts,
              total: deleted ? 1 : 2,
              items: [
                PlatformPublicPost(
                  id: deleted ? 6 : 5,
                  title: deleted ? '留下的一篇' : '刚删掉的帖子',
                ),
              ],
            ),
            reviews: PlatformPublicProfilePage<PlatformPublicReview>(
              page: request.reviews,
              total: 8,
              hasMore: request.reviews == 1,
              items: [
                PlatformPublicReview(
                  id: 20 + request.reviews,
                  bookId: 7,
                  bookTitle: '晨光',
                  text: '书评第 ${request.reviews} 页',
                ),
              ],
            ),
            works: PlatformPublicProfilePage<PlatformPublicWork>(
              page: request.works,
              total: 2,
              hasMore: request.works == 1,
              items: [
                PlatformPublicWork(
                  id: 7,
                  title: '晨光',
                  description: '作品第 ${request.works} 页',
                ),
              ],
            ),
          ),
        );
      });

      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.text('作品 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('下一页'));
      await tester.pumpAndSettle();
      expect(find.text('作品第 2 页'), findsOneWidget);

      await tester.tap(find.text('书评 8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('下一页'));
      await tester.pump();
      expect(api.requests.last.reviews, 2);

      eventBus.fire(const ClubTopicDeleted(5, 66002));
      await tester.pump();
      expect(api.requests.length, 3);
      eventBus.fire(const ClubTopicDeleted(5, 66001));
      await tester.pumpAndSettle();

      expect(api.requests.last, (
        code: 66001,
        posts: 1,
        reviews: 1,
        paragraphs: 1,
        works: 2,
      ));
      expect(find.text('书评第 1 页'), findsOneWidget);
      expect(find.text('帖子 1'), findsOneWidget);

      staleReviewPage.complete(
        const PlatformPublicProfile(
          userCode: 66001,
          nickname: '山海读者',
          posts: PlatformPublicProfilePage<PlatformPublicPost>(
            total: 2,
            items: [PlatformPublicPost(id: 5, title: '过期帖子响应')],
          ),
          reviews: PlatformPublicProfilePage<PlatformPublicReview>(
            page: 2,
            total: 8,
            items: [
              PlatformPublicReview(
                id: 22,
                bookId: 7,
                bookTitle: '晨光',
                text: '过期书评响应',
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('书评第 1 页'), findsOneWidget);
      expect(find.text('过期书评响应'), findsNothing);

      await tester.tap(find.text('帖子 1'));
      await tester.pumpAndSettle();
      expect(find.text('留下的一篇'), findsOneWidget);
      expect(find.text('过期帖子响应'), findsNothing);
    },
  );

  testWidgets('profile adapts to dark theme, narrow width and large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(300, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _ProfileApi(
      (_) async => const PlatformPublicProfile(
        userCode: 66001,
        nickname: '一位名字很长的书友',
        badges: ['阅读者', '喜欢长篇故事'],
        author: PlatformPublicAuthor(title: '笔锋', bio: '在故事和日常之间，留下认真读过的痕迹。'),
        posts: PlatformPublicProfilePage<PlatformPublicPost>(
          total: 1,
          items: [
            PlatformPublicPost(id: 5, title: '一则记录', text: '把最近读到的故事认真记下来。'),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: PublicUserProfilePage(userCode: 66001, api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('一位名字很长的书友'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('一则记录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a stale response cannot replace a newly selected user', (
    tester,
  ) async {
    final first = Completer<PlatformPublicProfile>();
    final api = _ProfileApi(
      (request) => request.code == 66001
          ? first.future
          : Future.value(
              const PlatformPublicProfile(userCode: 66002, nickname: '当前书友'),
            ),
    );
    await tester.pumpWidget(_app(api));
    await tester.pumpWidget(_app(api, userCode: 66002));
    await tester.pumpAndSettle();
    first.complete(
      const PlatformPublicProfile(userCode: 66001, nickname: '旧书友'),
    );
    await tester.pumpAndSettle();
    expect(find.text('当前书友'), findsOneWidget);
    expect(find.text('旧书友'), findsNothing);
  });
}
