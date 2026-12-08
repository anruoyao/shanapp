import 'dart:convert';

import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/reader/reader_preferences.dart';
import 'package:book/reader/sample_reader_content.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/read_book.dart';
import 'package:book/view/book/reader_title_page.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart' as reader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  setUp(() async {
    for (final key in SpUtil.getKeys().toList()) {
      await SpUtil.remove(key);
    }
  });

  testWidgets(
    'reader crosses chapters, saves settings and resumes after back',
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final book = SampleReaderContent.createBook();
      final shelf = ShelfModel()..shelf = [book];
      final books = _Books(book);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            shelfModelProvider.overrideWith((ref) => shelf),
            readerBookRepositoryProvider.overrideWithValue(books),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(builder: (_) => ReadBook(book)),
                    ),
                    child: const Text('打开示例'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开示例'));
      await tester.pumpAndSettle();
      var widget = tester.widget<reader.BookReader>(
        find.byType(reader.BookReader),
      );
      expect(widget.controller!.isReady, isTrue);
      expect(widget.controller!.chapterCount, 3);
      expect(find.widgetWithText(ReaderTitlePage, book.name), findsOneWidget);
      expect(find.text('开始阅读'), findsNothing);
      expect(find.byTooltip('关闭阅读'), findsNothing);
      expect(widget.controller!.position!.isTitlePage, isTrue);
      await tester.flingFrom(
        const Offset(340, 425),
        const Offset(-230, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(widget.controller!.position!.isTitlePage, isFalse);
      expect(widget.controller!.chapterIndex, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开示例'));
      await tester.pumpAndSettle();
      widget = tester.widget<reader.BookReader>(find.byType(reader.BookReader));
      expect(widget.controller!.chapterIndex, 0);
      expect(widget.controller!.position!.isTitlePage, isFalse);
      widget.controller!.goToChapter(1);
      await tester.pumpAndSettle();
      widget.controller!.nextPage();
      await tester.pumpAndSettle();
      expect(widget.controller!.position!.chapterIndex, 1);
      expect(widget.controller!.position!.charOffset, greaterThan(0));
      widget.controller!.toggleBookmark();
      widget.config!.increaseFont();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReadBook), findsNothing);
      expect(find.text('打开示例'), findsOneWidget);
      expect(books.savedChapters, contains(1));
      expect(
        (await const LocalReaderBookmarkStore().load(book.id)),
        hasLength(1),
      );

      await tester.tap(find.text('打开示例'));
      await tester.pumpAndSettle();
      widget = tester.widget<reader.BookReader>(find.byType(reader.BookReader));
      expect(widget.controller!.chapterIndex, 1);
      expect(widget.controller!.position!.charOffset, greaterThan(0));
      expect(widget.config!.fontSize, 20);
      expect(tester.takeException(), isNull);

      // System back closes the reader's menu first, then exits the route.
      await tester.tapAt(const Offset(200, 380));
      await tester.pumpAndSettle();
      expect(widget.controller!.isMenuVisible, isTrue);
      final labels = reader.ReaderLabels.forLanguageCode('zh');
      await tester.tap(find.text(labels.settingsMenu));
      await tester.pumpAndSettle();
      for (final mode in [
        labels.flipSimulation,
        labels.flipCover,
        labels.flipSlide,
        labels.flipVertical,
      ]) {
        expect(find.text(mode), findsOneWidget);
      }
      expect(find.text(labels.flipNone), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReadBook), findsOneWidget);
      expect(widget.controller!.isMenuVisible, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReadBook), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('scrolls past the title and can exit with or without saving', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final config = reader.ReaderConfig()
      ..setFlipType(reader.FlipType.scrollVertical)
      ..setTheme(reader.ReaderTheme.night);
    await ReaderPreferences.saveConfig(config);
    config.dispose();
    final book = SampleReaderContent.createBook();
    final shelf = _TestShelf();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shelfModelProvider.overrideWith((ref) => shelf),
          readerBookRepositoryProvider.overrideWithValue(_Books(book)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => ReadBook(book)),
                ),
                child: const Text('打开示例'),
              ),
            ),
          ),
        ),
      ),
    );
    final open = find.text('打开示例');
    await tester.tap(open);
    await tester.pumpAndSettle();
    final controller = tester
        .widget<reader.BookReader>(find.byType(reader.BookReader))
        .controller!;
    expect(controller.position!.isTitlePage, isTrue);
    await tester.flingFrom(const Offset(180, 600), const Offset(0, -440), 1800);
    await tester.pumpAndSettle();
    expect(controller.position!.isTitlePage, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final dialog = find.widgetWithText(AlertDialog, '收藏这本书？');
    expect(dialog, findsOneWidget);
    expect(
      tester.widget<AlertDialog>(dialog).backgroundColor,
      reader.ReaderTheme.night.panelColor,
    );
    expect(
      find.descendant(of: dialog, matching: find.text(book.name)),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.byType(ReadBook), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('暂不加入'));
    await tester.pumpAndSettle();
    expect(open, findsOneWidget);
    expect(shelf.shelf, isEmpty);

    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('加入书架'));
    await tester.pumpAndSettle();
    expect(open, findsOneWidget);
    expect(shelf.isOnShelf(book.id), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'opens an inline badge and removes it after deleting the last comment',
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await SpUtil.putString(PrefsKeys.platformToken, 'fixture');
      final book = Book(
        id: 'fixture',
        sourceUrl: 'platform://shbook',
        name: '海风',
      );
      final hash = sha256.convert(utf8.encode(_CommentChapter.body)).toString();
      final api = PlatformApi(
        dio: Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (request, handler) {
                final query = request.queryParameters;
                if (request.method == 'POST') {
                  expect(request.data, containsPair('comment_id', 7));
                  expect(request.data, containsPair('action', 'delete'));
                }
                handler.resolve(
                  Response(
                    requestOptions: request,
                    data: {
                      'code': 0,
                      'data': request.method == 'POST'
                          ? null
                          : query['paragraph'] == null
                          ? {
                              'paragraphs': [
                                {'paragraph': 2, 'hash': hash, 'count': 1},
                              ],
                            }
                          : {
                              'total': 1,
                              'list': [
                                {
                                  'id': 7,
                                  'author': '读者甲',
                                  'text': '喜欢这个开头。',
                                  'is_mine': true,
                                },
                              ],
                            },
                    },
                  ),
                );
              },
            ),
          ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            shelfModelProvider.overrideWith(
              (ref) => ShelfModel()..shelf = [book],
            ),
            readerBookRepositoryProvider.overrideWithValue(_Books(book)),
            novelContentRepositoryProvider.overrideWithValue(_CommentChapter()),
          ],
          child: MaterialApp(home: ReadBook(book, api: api)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(340, 425));
      await tester.pumpAndSettle();

      final badge = find.text('1').hitTestable();
      expect(badge, findsOneWidget);
      expect(tester.getCenter(badge).dx, lessThan(200));
      await tester.tap(badge);
      await tester.pumpAndSettle();
      expect(find.text('1 条段评'), findsOneWidget);
      await tester.tap(find.byTooltip('段评操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除这条段评'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认删除'));
      await tester.pumpAndSettle();
      expect(find.text('0 条段评'), findsOneWidget);
      await tester.tap(find.byTooltip('收起段评'));
      await tester.pumpAndSettle();
      expect(badge, findsNothing);
    },
  );
}

class _CommentChapter extends NovelContentRepository {
  static const body = '海风。';

  @override
  Future<List<ChapterTocEntry>> loadCatalog(Book book) async => [
    ChapterTocEntry(id: 'chapter', title: '第一章', url: '101'),
  ];

  @override
  Future<String> loadChapter(Book book, ChapterTocEntry chapter) async => body;
}

class _TestShelf extends ShelfModel {
  @override
  Future<void> addBook(Book book) async {
    shelf = [...shelf, book];
  }
}

class _Books extends BookRepository {
  _Books(this.book);
  final Book book;
  final savedChapters = <int>[];
  @override
  Future<Book?> getById(String id) async => book;
  @override
  Future<void> ensureExists(Book book) async {}
  @override
  Future<int> saveProgress({
    required String bookId,
    required int chapterIndex,
    required int pageIndex,
    double scrollOffset = 0,
    String? readingChapter,
  }) async {
    book.chapterIndex = chapterIndex;
    book.readingChapter = readingChapter ?? '';
    savedChapters.add(chapterIndex);
    return 1;
  }
}
