import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/reader/reader_preferences.dart';
import 'package:book/reader/sample_reader_content.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/read_book.dart';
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
