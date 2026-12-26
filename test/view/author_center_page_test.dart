import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_assistant_pages.dart';
import 'package:book/view/person/author_center_page.dart';
import 'package:book/view/person/author_chapter_draft_store.dart';
import 'package:book/view/person/author_editor_page.dart';
import 'package:book/view/person/author_studio_dashboard.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:book/view/person/author_studio_works.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _book = PlatformAuthorBook(
  id: 42,
  title: '测试作品',
  categoryId: 3,
  editorName: '责编小林',
  chapterCount: 1,
  wordCount: 12,
  status: 1,
);
const _chapter = PlatformAuthorChapter(
  id: 7,
  title: '第一章',
  status: 1,
  words: 12,
  content: '原文',
  authorNote: '感谢阅读',
);

class _AuthorApi extends PlatformApi {
  int overviewCalls = 0;
  PlatformAuthorChapterEdit? saved;
  bool deleted = false;
  int calendarCalls = 0;
  bool failNextRevisionZeroDraftSave = false;
  final Map<String, PlatformAuthorChapterDraft> drafts = {};

  @override
  Future<PlatformAuthorOverview> authorOverview(PlatformAccount account) async {
    overviewCalls++;
    return const PlatformAuthorOverview(
      books: [_book],
      categories: [PlatformAuthorCategory(id: 3, name: '玄幻')],
      bookCount: 1,
      chapterCount: 1,
      wordCount: 12,
    );
  }

  @override
  Future<PlatformAuthorWork> authorWork(
    PlatformAccount account,
    int bookId, {
    int? chapterLimit,
    int? chapterBefore,
    bool includeChapters = true,
  }) async => PlatformAuthorWork(
    book: _book,
    chapters: deleted || !includeChapters ? [] : [_chapter],
  );

  @override
  Future<PlatformAuthorChapter> authorChapter(
    PlatformAccount account,
    int bookId,
    int chapterId,
  ) async => _chapter;

  @override
  Future<PlatformAuthorChapter> saveAuthorChapter(
    PlatformAccount account,
    PlatformAuthorChapterEdit edit,
  ) async {
    saved = edit;
    if (edit.draftCreateKey case final key?) drafts.remove(key);
    return _chapter;
  }

  @override
  Future<List<PlatformAuthorChapterDraft>> authorChapterDrafts(
    PlatformAccount account,
    int bookId, {
    bool includeMuted = true,
  }) async => [
    for (final draft in drafts.values)
      if (draft.accountId == account.id &&
          draft.bookId == bookId &&
          (includeMuted || !draft.muted))
        draft,
  ];

  @override
  Future<PlatformAuthorChapterDraft> saveAuthorChapterDraft(
    PlatformAccount account, {
    required int bookId,
    required String createKey,
    required String title,
    required String content,
    required String authorNote,
    bool muted = false,
    required int expectedRevision,
  }) async {
    final current = drafts[createKey];
    if (expectedRevision == 0 &&
        current == null &&
        failNextRevisionZeroDraftSave) {
      failNextRevisionZeroDraftSave = false;
      throw PlatformApiException(-1, '模拟云端暂不可用');
    }
    final revision = current?.revision ?? 0;
    if (revision != expectedRevision) {
      throw PlatformApiException(409, '云端草稿版本冲突');
    }
    final draft = PlatformAuthorChapterDraft(
      id: current?.id ?? 4294967296 + drafts.length,
      accountId: account.id,
      bookId: bookId,
      createKey: createKey,
      title: title,
      content: content,
      authorNote: authorNote,
      muted: current?.muted ?? muted,
      revision: revision + 1,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    drafts[createKey] = draft;
    return draft;
  }

  @override
  Future<PlatformAuthorChapterDraft> setAuthorChapterDraftMuted(
    PlatformAccount account, {
    required int bookId,
    required String createKey,
    required bool muted,
  }) async {
    final current = drafts[createKey];
    if (current == null ||
        current.accountId != account.id ||
        current.bookId != bookId) {
      throw PlatformApiException(404, '云端草稿不存在');
    }
    final updated = PlatformAuthorChapterDraft(
      id: current.id,
      accountId: current.accountId,
      bookId: current.bookId,
      createKey: current.createKey,
      title: current.title,
      content: current.content,
      authorNote: current.authorNote,
      muted: muted,
      revision: current.revision,
      updatedAtMs: current.updatedAtMs,
    );
    drafts[createKey] = updated;
    return updated;
  }

  @override
  Future<void> deleteAuthorChapterDraft(
    PlatformAccount account, {
    required int bookId,
    required String createKey,
  }) async {
    final current = drafts[createKey];
    if (current?.accountId == account.id && current?.bookId == bookId) {
      drafts.remove(createKey);
    }
  }

  @override
  Future<void> deleteAuthorChapters(
    PlatformAccount account,
    int bookId,
    Set<int> ids,
  ) async {
    expect(ids, {7});
    deleted = true;
  }

  @override
  Future<PlatformAuthorCalendar> authorCalendar(
    PlatformAccount account, {
    String? month,
  }) async {
    calendarCalls++;
    final today = DateTime.now();
    final todayKey =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    return PlatformAuthorCalendar(
      month: month ?? '',
      days: [
        PlatformAuthorCalendarDay(date: todayKey, words: 36, chapters: 1),
        PlatformAuthorCalendarDay(
          date: DateTime(
            today.year,
            today.month,
            today.day - 1,
          ).toIso8601String().substring(0, 10),
          words: 17,
          chapters: 2,
        ),
      ],
      totalWords: 53,
      totalChapters: 3,
      writingDays: 2,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  setUp(() async => PlatformSession.clear());

  testWidgets('guest author center requires login and does not call API', (
    tester,
  ) async {
    final api = _AuthorApi();
    await tester.pumpWidget(MaterialApp(home: AuthorCenterPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('登录后继续'), findsOneWidget);
    expect(api.overviewCalls, 0);
  });

  testWidgets('account changes clear the prior owner workspace', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author-a', user: PlatformUser(ucode: 8));
    final api = _AuthorApi();
    await tester.pumpWidget(MaterialApp(home: AuthorCenterPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('测试作品'), findsOneWidget);
    expect(api.overviewCalls, 1);

    await PlatformSession.save(
      token: 'author-b',
      user: PlatformUser(ucode: 9, nickname: '另一位作者'),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录账号已变更'), findsOneWidget);
    expect(find.text('测试作品'), findsNothing);
    expect(api.overviewCalls, 1);
  });

  testWidgets('studio dock opens the per-work data page', (tester) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    await tester.pumpWidget(
      MaterialApp(home: AuthorCenterPage(api: _AuthorApi())),
    );
    await tester.pumpAndSettle();

    expect(find.text('返回读者端'), findsNothing);
    await tester.tap(find.text('数据').first);
    await tester.pumpAndSettle();

    expect(find.text('作品数据'), findsOneWidget);
    expect(find.text('每日数据'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mine page keeps profile copy open without a wallet card', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudioMineTab(
            api: _AuthorApi(),
            account: PlatformSession.account!,
            user: PlatformUser(ucode: 8, nickname: '作者'),
            overview: const PlatformAuthorOverview(
              books: [_book],
              categories: [PlatformAuthorCategory(id: 3, name: '玄幻')],
              bookCount: 1,
              chapterCount: 1,
              wordCount: 12,
            ),
            selectedBook: _book,
            active: false,
            onSelect: (_) {},
            onOpenWork: (_) {},
            onOpenWorks: () {},
            onCreate: () {},
            onOpenCalendar: () {},
            onOpenData: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('创作服务'), findsOneWidget);
    expect(find.text('平台账户'), findsNothing);
    expect(find.text('作者'), findsOneWidget);
  });

  testWidgets('mine work selector opens a rounded bottom sheet', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    const secondBook = PlatformAuthorBook(
      id: 84,
      title: '另一部作品',
      categoryId: 3,
      chapterCount: 4,
      wordCount: 1080,
      status: 2,
    );
    PlatformAuthorBook? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudioMineTab(
            api: _AuthorApi(),
            account: PlatformSession.account!,
            user: PlatformUser(ucode: 8, nickname: '作者'),
            overview: const PlatformAuthorOverview(
              books: [_book, secondBook],
              categories: [PlatformAuthorCategory(id: 3, name: '玄幻')],
              bookCount: 2,
              chapterCount: 5,
              wordCount: 1092,
            ),
            selectedBook: _book,
            active: false,
            onSelect: (book) => selected = book,
            onOpenWork: (_) {},
            onOpenWorks: () {},
            onCreate: () {},
            onOpenCalendar: () {},
            onOpenData: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('选择作品'));
    await tester.pumpAndSettle();
    expect(find.text('选择作品'), findsOneWidget);
    expect(find.text('另一部作品'), findsOneWidget);
    await tester.tap(find.text('另一部作品').last);
    await tester.pumpAndSettle();
    expect(selected?.id, secondBook.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('works switch by horizontal swipe, not a menu or arrow button', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    const secondBook = PlatformAuthorBook(
      id: 84,
      title: '另一部作品',
      categoryId: 3,
      chapterCount: 4,
      wordCount: 1080,
      status: 2,
    );
    PlatformAuthorBook? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudioWorksTab(
            books: const [_book, secondBook],
            selectedBook: _book,
            accountCreatedAt: null,
            busy: false,
            onRefresh: () async {},
            onSelect: (book) => selected = book,
            onCreate: () {},
            onOpenCalendar: () {},
            onOpenWork: (_) {},
            onOpenChapters: (_) {},
            onWrite: (_) {},
            onOpenContract: (_) {},
            onOpenSettings: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('测试作品'), findsOneWidget);
    expect(find.byTooltip('打开作品：测试作品'), findsNothing);
    expect(find.byTooltip('切换作品'), findsNothing);
    await tester.fling(find.byType(PageView), const Offset(-520, 0), 1100);
    await tester.pumpAndSettle();

    expect(selected?.id, secondBook.id);
    expect(find.text('另一部作品'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar day cells omit repeated zero chapter/word labels', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    final api = _AuthorApi();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthorCalendarPage(api: api, account: PlatformSession.account!),
      ),
    );
    await tester.pumpAndSettle();

    expect(api.calendarCalls, 1);
    expect(find.textContaining('0章'), findsNothing);
    expect(find.textContaining('0字'), findsNothing);
    expect(find.text('36'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar opens past-day details and rejects future selection', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    await tester.pumpWidget(
      MaterialApp(
        home: AuthorCalendarPage(
          api: _AuthorApi(),
          account: PlatformSession.account!,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final today = DateTime.now();
    if (today.day > 1) {
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      final pastDay = find.text('${yesterday.day}');
      await tester.ensureVisible(pastDay);
      await tester.pumpAndSettle();
      await tester.tap(pastDay);
      await tester.pumpAndSettle();
      expect(find.textContaining('新增 2 章 · 17 字'), findsOneWidget);

      final monthEnd = DateTime(today.year, today.month + 1, 0).day;
      if (today.day < monthEnd) {
        final future = find.text('${today.day + 1}');
        expect(future, findsOneWidget);
        await tester.ensureVisible(future);
        await tester.pumpAndSettle();
        await tester.tap(future, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.textContaining('新增 2 章 · 17 字'), findsOneWidget);
      }
    }
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('create-work category and audience open designed bottom sheets', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    await tester.pumpWidget(
      MaterialApp(
        home: AuthorStudioTheme(
          child: AuthorBookEditorPage(
            api: _AuthorApi(),
            account: PlatformSession.account!,
            categories: const [PlatformAuthorCategory(id: 3, name: '玄幻')],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    await tester.tap(find.text('作品分类 *'));
    await tester.pumpAndSettle();
    expect(find.text('选择作品分类 *'), findsOneWidget);
    await tester.tap(find.text('玄幻').last);
    await tester.pumpAndSettle();
    expect(find.text('玄幻'), findsOneWidget);

    await tester.tap(find.text('目标读者 *'));
    await tester.pumpAndSettle();
    expect(find.text('选择目标读者 *'), findsOneWidget);
    await tester.tap(find.text('男频').last);
    await tester.pumpAndSettle();
    expect(find.text('男频'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chapter draft waits three seconds and title edits overwrite', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    final api = _AuthorApi();
    const store = AuthorChapterDraftStore();
    for (final old in await store.listFor(
      accountId: 8,
      bookId: 42,
      chapterId: 0,
    )) {
      await store.delete(old);
    }

    await tester.pumpWidget(
      MaterialApp(
        home: AuthorStudioTheme(
          child: AuthorChapterEditorPage(
            key: const ValueKey('autosave-editor'),
            api: api,
            account: PlatformSession.account!,
            book: _book,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '第一版标题');
    await tester.enterText(find.byType(TextFormField).at(1), '章节正文内容');
    await tester.pump(const Duration(seconds: 2));
    expect(
      await store.listFor(accountId: 8, bookId: 42, chapterId: 0),
      isEmpty,
    );

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    var drafts = await store.listFor(accountId: 8, bookId: 42, chapterId: 0);
    expect(drafts, hasLength(1));
    final stableKey = drafts.single.draftKey;
    expect(drafts.single.title, '第一版标题');
    expect(api.drafts[stableKey]?.title, '第一版标题');
    expect(drafts.single.serverRevision, greaterThan(0));

    await tester.enterText(find.byType(TextFormField).first, '修改后的标题');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    drafts = await store.listFor(accountId: 8, bookId: 42, chapterId: 0);
    expect(drafts, hasLength(1));
    expect(drafts.single.draftKey, stableKey);
    expect(drafts.single.title, '修改后的标题');
    expect(api.drafts[stableKey]?.title, '修改后的标题');

    await tester.tap(find.text('提交章节'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认提交'));
    await tester.pumpAndSettle();
    expect(
      await store.listFor(accountId: 8, bookId: 42, chapterId: 0),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('muted chapter draft stays available but does not prompt again', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    final api = _AuthorApi();
    const store = AuthorChapterDraftStore();
    for (final old in await store.listFor(
      accountId: 8,
      bookId: 42,
      chapterId: 0,
    )) {
      await store.delete(old);
    }
    await store.save(
      AuthorChapterDraft(
        accountId: 8,
        bookId: 42,
        chapterId: 0,
        draftKey: 'muted-test',
        title: '保留的草稿',
        content: '草稿正文预览',
        authorNote: '',
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AuthorStudioTheme(
          child: AuthorChapterEditorPage(
            key: const ValueKey('prompt-editor'),
            api: api,
            account: PlatformSession.account!,
            book: _book,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('继续写作？'), findsOneWidget);
    await tester.tap(find.text('不再提醒'));
    await tester.pumpAndSettle();
    var drafts = await store.listFor(accountId: 8, bookId: 42, chapterId: 0);
    expect(drafts, hasLength(1));
    expect(drafts.single.muted, isTrue);
    expect(
      await store.listFor(
        accountId: 8,
        bookId: 42,
        chapterId: 0,
        includeMuted: false,
      ),
      isEmpty,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AuthorStudioTheme(
          child: AuthorChapterEditorPage(
            key: const ValueKey('second-editor'),
            api: api,
            account: PlatformSession.account!,
            book: _book,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('继续写作？'), findsNothing);
    await tester.tap(find.byTooltip('章节草稿箱'));
    await tester.pumpAndSettle();
    expect(find.text('章节草稿箱'), findsOneWidget);
    expect(find.text('已静音'), findsOneWidget);
    await tester.tap(find.text('恢复提醒'));
    await tester.pumpAndSettle();
    drafts = await store.listFor(accountId: 8, bookId: 42, chapterId: 0);
    expect(drafts.single.muted, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cloud chapter draft restores in another editor session', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    const store = AuthorChapterDraftStore();
    for (final old in await store.listFor(
      accountId: 8,
      bookId: 42,
      chapterId: 0,
    )) {
      await store.delete(old);
    }
    final api = _AuthorApi();
    const key = '00112233445566778899aabbccddeeff';
    api.drafts[key] = PlatformAuthorChapterDraft(
      id: 4294967296,
      accountId: 8,
      bookId: 42,
      createKey: key,
      title: '来自另一台设备',
      content: '另一台设备的云端正文',
      authorNote: '云端作者话',
      muted: false,
      revision: 4,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AuthorStudioTheme(
          child: AuthorChapterEditorPage(
            api: api,
            account: PlatformSession.account!,
            book: _book,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('继续写作？'), findsOneWidget);
    await tester.tap(find.text('继续写作'));
    await tester.pumpAndSettle();

    final fields = tester.widgetList<TextFormField>(find.byType(TextFormField));
    expect(fields.first.controller?.text, '来自另一台设备');
    expect(fields.elementAt(1).controller?.text, '另一台设备的云端正文');
    expect(find.textContaining('已同步到账号云端'), findsOneWidget);
    expect(
      (await store.listFor(
        accountId: 8,
        bookId: 42,
        chapterId: 0,
      )).single.serverRevision,
      4,
    );
    expect(tester.takeException(), isNull);
  });

  test('cloud draft conflict preserves local and remote revisions', () async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    const store = AuthorChapterDraftStore();
    for (final old in await store.listFor(
      accountId: 8,
      bookId: 42,
      chapterId: 0,
    )) {
      await store.delete(old);
    }
    const key = '00112233445566778899aabbccddeeff';
    final base = AuthorChapterDraft.fingerprintFor('原云稿标题', '原云端正文', '', false);
    await store.save(
      AuthorChapterDraft(
        accountId: 8,
        bookId: 42,
        chapterId: 0,
        draftKey: key,
        title: '本机修改标题',
        content: '本机离线修改正文',
        authorNote: '',
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        serverId: 4294967296,
        serverRevision: 1,
        syncedFingerprint: base,
      ),
    );
    final api = _AuthorApi();
    api.drafts[key] = PlatformAuthorChapterDraft(
      id: 4294967296,
      accountId: 8,
      bookId: 42,
      createKey: key,
      title: '另一台设备修改标题',
      content: '另一台设备修改正文',
      authorNote: '',
      muted: false,
      revision: 2,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    final merged = await store.syncFor(
      api: api,
      account: PlatformSession.account!,
      bookId: 42,
    );
    expect(merged, hasLength(2));
    expect(merged.map((draft) => draft.title), contains('另一台设备修改标题'));
    expect(merged.map((draft) => draft.title), contains('本机修改标题'));
    expect(merged.map((draft) => draft.draftKey).toSet(), hasLength(2));
  });

  test(
    'clean local mirror is removed when cloud draft was submitted',
    () async {
      await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
      const store = AuthorChapterDraftStore();
      for (final old in await store.listFor(
        accountId: 8,
        bookId: 42,
        chapterId: 0,
      )) {
        await store.delete(old);
      }
      const key = 'fedcba98765432100123456789abcdef';
      final fingerprint = AuthorChapterDraft.fingerprintFor(
        '已提交章节',
        '提交的正文',
        '',
        false,
      );
      await store.save(
        AuthorChapterDraft(
          accountId: 8,
          bookId: 42,
          chapterId: 0,
          draftKey: key,
          title: '已提交章节',
          content: '提交的正文',
          authorNote: '',
          updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          serverId: 4294967296,
          serverRevision: 3,
          syncedFingerprint: fingerprint,
        ),
      );

      final drafts = await store.syncFor(
        api: _AuthorApi(),
        account: PlatformSession.account!,
        bookId: 42,
      );
      expect(drafts, isEmpty);
      expect(
        await store.listFor(accountId: 8, bookId: 42, chapterId: 0),
        isEmpty,
      );
    },
  );

  testWidgets('fork upload retry keeps the new key and does not duplicate', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    const store = AuthorChapterDraftStore();
    for (final old in await store.listFor(
      accountId: 8,
      bookId: 42,
      chapterId: 0,
    )) {
      await store.delete(old);
    }
    const key = '1234567890abcdef1234567890abcdef';
    final api = _AuthorApi();
    api.drafts[key] = PlatformAuthorChapterDraft(
      id: 4294967296,
      accountId: 8,
      bookId: 42,
      createKey: key,
      title: '云端原稿',
      content: '云端原文',
      authorNote: '',
      muted: false,
      revision: 1,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AuthorStudioTheme(
          child: AuthorChapterEditorPage(
            api: api,
            account: PlatformSession.account!,
            book: _book,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续写作'));
    await tester.pumpAndSettle();

    api.drafts[key] = PlatformAuthorChapterDraft(
      id: 4294967296,
      accountId: 8,
      bookId: 42,
      createKey: key,
      title: '另一设备的新标题',
      content: '另一设备的新正文',
      authorNote: '',
      muted: false,
      revision: 2,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    api.failNextRevisionZeroDraftSave = true;
    await tester.enterText(find.byType(TextFormField).first, '本机冲突后新稿');
    await tester.enterText(find.byType(TextFormField).at(1), '本机冲突后正文');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    var localDrafts = await store.listFor(
      accountId: 8,
      bookId: 42,
      chapterId: 0,
    );
    expect(localDrafts, hasLength(1));
    final forkKey = localDrafts.single.draftKey;
    expect(forkKey, isNot(key));
    expect(localDrafts.single.serverRevision, 0);
    expect(api.drafts[key]?.title, '另一设备的新标题');

    await tester.tap(find.text('保存草稿'));
    await tester.pumpAndSettle();
    localDrafts = await store.listFor(accountId: 8, bookId: 42, chapterId: 0);
    expect(localDrafts, hasLength(1));
    expect(localDrafts.single.draftKey, forkKey);
    expect(localDrafts.single.serverRevision, greaterThan(0));
    expect(api.drafts, hasLength(2));
    expect(api.drafts[forkKey]?.title, '本机冲突后新稿');
    expect(tester.takeException(), isNull);
  });

  testWidgets('data tab lists each work and opens its matching detail', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const secondBook = PlatformAuthorBook(
      id: 84,
      title: '另一部作品',
      categoryId: 3,
      chapterCount: 4,
      wordCount: 1080,
      status: 2,
    );
    PlatformAuthorBook? selected;
    final opened = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudioDataTab(
            books: const [_book, secondBook],
            selectedBook: _book,
            onSelect: (book) => selected = book,
            onOpenMetrics: (book) => opened.add('metrics:${book.id}'),
            onOpenDailyEarnings: (book) => opened.add('daily:${book.id}'),
            onOpenMonthlyEarnings: (book) => opened.add('monthly:${book.id}'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('作品数据'), findsOneWidget);
    expect(find.text('测试作品'), findsOneWidget);
    expect(find.text('另一部作品'), findsOneWidget);
    expect(find.text('12字'), findsOneWidget);
    expect(find.text('1080字'), findsOneWidget);
    final dataAction = find.bySemanticsLabel('测试作品，每日数据，查看阅读与互动趋势');
    expect(dataAction, findsOneWidget);

    await tester.tap(dataAction);
    await tester.pump();
    expect(selected?.id, _book.id);
    expect(opened, ['metrics:${_book.id}']);

    await tester.tap(find.text('日收益').first);
    await tester.pump();
    await tester.tap(find.text('月稿费').first);
    await tester.pump();
    expect(opened, [
      'metrics:${_book.id}',
      'daily:${_book.id}',
      'monthly:${_book.id}',
    ]);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('author can open work, edit chapter and delete it natively', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    final api = _AuthorApi();
    await tester.pumpWidget(MaterialApp(home: AuthorCenterPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('创建作品'), findsOneWidget);
    await tester.tap(find.text('测试作品'));
    await tester.pumpAndSettle();
    expect(find.text('责编小林'), findsOneWidget);
    await tester.tap(find.text('章节管理'));
    await tester.pumpAndSettle();
    expect(find.text('新增章节'), findsOneWidget);
    await tester.tap(find.text('第一章'));
    await tester.pumpAndSettle();
    expect(find.text('原文'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '修改后的章节');
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(api.saved?.title, '修改后的章节');
    expect(api.saved?.content, '原文');
    expect(api.saved?.authorNote, '感谢阅读');
    await tester.tap(find.text('批量删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除所选 (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(api.deleted, isTrue);
    expect(find.text('尚无章节，点击新增章节开始创作。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
