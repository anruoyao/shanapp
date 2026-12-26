import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_work_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _account = (id: 8, token: 'author-token');
const _book = PlatformAuthorBook(
  id: 42,
  title: '测试作品',
  categoryId: 3,
  chapterCount: 100,
);

PlatformAuthorWork _page(Iterable<int> ids, {int? nextBefore}) =>
    PlatformAuthorWork(
      book: _book,
      chapterNextBefore: nextBefore,
      chapters: [
        for (final id in ids)
          PlatformAuthorChapter(id: id, title: '章节 $id', status: 1, words: 12),
      ],
    );

class _PagedAuthorApi extends PlatformApi {
  _PagedAuthorApi(this.fetch);

  final Future<PlatformAuthorWork> Function(int?) fetch;
  final requests = <int?>[];
  Set<int>? deleted;

  @override
  Future<PlatformAuthorWork> authorWork(
    PlatformAccount account,
    int bookId, {
    int? chapterLimit,
    int? chapterBefore,
    bool includeChapters = true,
  }) {
    expect(account, _account);
    expect(bookId, _book.id);
    expect(chapterLimit, 50);
    expect(includeChapters, isTrue);
    requests.add(chapterBefore);
    return fetch(chapterBefore);
  }

  @override
  Future<void> deleteAuthorChapters(
    PlatformAccount account,
    int bookId,
    Set<int> chapterIds,
  ) async {
    expect(account, _account);
    expect(bookId, _book.id);
    deleted = Set.of(chapterIds);
  }
}

Future<void> _openChapters(WidgetTester tester, _PagedAuthorApi api) async {
  await PlatformSession.save(
    token: _account.token,
    user: PlatformUser(ucode: _account.id),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: AuthorChaptersPage(api: api, account: _account, bookId: _book.id),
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
  setUp(() async => PlatformSession.clear());

  testWidgets(
    'chapter pages are lazy and keep explicit selection across retry',
    (tester) async {
      var initialLoads = 0;
      var moreLoads = 0;
      final api = _PagedAuthorApi((before) async {
        if (before == null) {
          return initialLoads++ == 0
              ? _page(List.generate(50, (index) => 100 - index), nextBefore: 51)
              : _page([200]);
        }
        expect(before, 51);
        if (moreLoads++ == 0) throw PlatformApiException(-1, '模拟网络中断');
        return _page([51, 50, 49]); // Defensive deduplication across pages.
      });
      await _openChapters(tester, api);

      expect(api.requests, [null]);
      expect(find.text('章节 100'), findsOneWidget);
      expect(find.text('章节 51'), findsNothing);
      await tester.tap(find.text('批量删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('章节 100'));
      await tester.pumpAndSettle();

      final more = find.text('加载更多章节');
      await tester.scrollUntilVisible(more, 500, maxScrolls: 20);
      await tester.pumpAndSettle();
      expect(api.requests, [null]);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('模拟网络中断'), findsOneWidget);
      expect(find.text('删除所选 (1)'), findsOneWidget);

      final retry = find.text('重试加载更多章节');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(api.requests, [null, 51, 51]);
      expect(more, findsNothing);
      expect(find.text('章节 51'), findsOneWidget);
      expect(find.byKey(const ValueKey(50)), findsOneWidget);
      await tester.ensureVisible(find.text('章节 50'));
      await tester.tap(find.text('章节 50'));
      await tester.pumpAndSettle();

      final deleteSelection = find.text('删除所选 (2)');
      await tester.ensureVisible(deleteSelection);
      await tester.tap(deleteSelection);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '删除'));
      await tester.pumpAndSettle();

      expect(api.deleted, {100, 50});
      expect(api.requests, [null, 51, 51, null]);
      expect(find.text('章节 200'), findsOneWidget);
    },
  );

  testWidgets('refresh wins over an in-flight load-more response', (
    tester,
  ) async {
    final pendingMore = Completer<PlatformAuthorWork>();
    var initialLoads = 0;
    final api = _PagedAuthorApi((before) async {
      if (before != null) return pendingMore.future;
      return initialLoads++ == 0 ? _page([10], nextBefore: 10) : _page([20]);
    });
    await _openChapters(tester, api);

    await tester.tap(find.text('加载更多章节'));
    await tester.pump();
    expect(api.requests, [null, 10]);
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    expect(find.text('章节 20'), findsOneWidget);

    pendingMore.complete(_page([9]));
    await tester.pumpAndSettle();
    expect(api.requests, [null, 10, null]);
    expect(find.text('章节 20'), findsOneWidget);
    expect(find.text('章节 9'), findsNothing);
    expect(find.text('加载更多章节'), findsNothing);
  });
}
