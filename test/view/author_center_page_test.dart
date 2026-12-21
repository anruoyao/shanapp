import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_center_page.dart';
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
    int bookId,
  ) async =>
      PlatformAuthorWork(book: _book, chapters: deleted ? [] : [_chapter]);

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
    return _chapter;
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

  testWidgets('author can open work, edit chapter and delete it natively', (
    tester,
  ) async {
    await PlatformSession.save(token: 'author', user: PlatformUser(ucode: 8));
    final api = _AuthorApi();
    await tester.pumpWidget(MaterialApp(home: AuthorCenterPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('创建作品'), findsOneWidget);
    await tester.tap(find.text('测试作品'));
    await tester.pumpAndSettle();
    expect(find.text('责编小林'), findsOneWidget);
    await tester.tap(find.text('章节管理'));
    await tester.pumpAndSettle();
    expect(find.text('新增章节'), findsOneWidget);
    await tester.tap(find.text('第一章'));
    await tester.pumpAndSettle();
    expect(find.text('原文'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, '章节标题 *'),
      '修改后的章节',
    );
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
