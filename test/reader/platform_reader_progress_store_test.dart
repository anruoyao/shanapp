import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart';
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

  Future<PlatformBookSource> source() async {
    final value = PlatformBookSource(
      book: Book(id: 'book', name: '示例'),
      repository: _Content(),
    );
    await value.loadManifest();
    return value;
  }

  test(
    'restores shelf chapter without interpreting old pages as characters',
    () async {
      final content = await source();
      final books = _Books(Book(id: 'book', chapterIndex: 1, pageIndex: 18));
      final store = PlatformReaderProgressStore(source: content, books: books);
      final result = await store.load('book');
      expect(result?.chapterIndex, 1);
      expect(result?.charOffset, 0);
    },
  );

  test('restores a stable chapter id after catalog order changes', () async {
    await SpUtil.putObject(PlatformReaderProgressStore.keyFor('book'), {
      'chapterId': 'second',
      'chapterIndex': 0,
      'charOffset': 321,
    });
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: _Books(Book(id: 'book')),
    );
    final result = await store.load('book');
    expect(result?.chapterIndex, 1);
    expect(result?.charOffset, 321);
  });

  test('ignores early writes before manifest/progress hydration', () async {
    final books = _Books(Book(id: 'book', chapterIndex: 1));
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: books,
    );
    await store.save('book', const ReadingPosition(chapterIndex: 0));
    await store.flush();
    expect(books.saved, isEmpty);
    expect(SpUtil.haveKey(PlatformReaderProgressStore.keyFor('book')), isFalse);
  });

  test(
    'serializes writes and persists the most recent exact position',
    () async {
      final books = _Books(Book(id: 'book'));
      final store = PlatformReaderProgressStore(
        source: await source(),
        books: books,
      );
      await store.load('book');
      final first = store.save(
        'book',
        const ReadingPosition(chapterIndex: 0, charOffset: 45),
      );
      final last = store.save(
        'book',
        const ReadingPosition(chapterIndex: 1, charOffset: 600),
      );
      await Future.wait([first, last]);
      await store.flush();
      expect(books.saved, [0, 1]);
      final saved = SpUtil.getObject(
        PlatformReaderProgressStore.keyFor('book'),
      )!;
      expect(saved['chapterId'], 'second');
      expect(saved['charOffset'], 600);
      expect(books.book.readingChapter, '第二章');
    },
  );

  test(
    'disabled store cannot recreate a discarded book on reader disposal',
    () async {
      final books = _Books(Book(id: 'book'));
      final store = PlatformReaderProgressStore(
        source: await source(),
        books: books,
      );
      await store.load('book');
      store.enabled = false;
      await store.save(
        'book',
        const ReadingPosition(chapterIndex: 1, charOffset: 50),
      );
      expect(books.saved, isEmpty);
      expect(books.ensureCount, 0);
    },
  );

  test(
    'a loading or failed chapter cannot overwrite an exact saved anchor',
    () async {
      final key = PlatformReaderProgressStore.keyFor('book');
      await SpUtil.putObject(key, {
        'chapterId': 'second',
        'chapterIndex': 1,
        'charOffset': 600,
      });
      final books = _Books(Book(id: 'book'));
      var ready = false;
      final store = PlatformReaderProgressStore(
        source: await source(),
        books: books,
        canSave: () => ready,
      );
      await store.load('book');
      await store.save('book', const ReadingPosition(chapterIndex: 1));
      expect(SpUtil.getObject(key)!['charOffset'], 600);
      expect(books.saved, isEmpty);
      ready = true;
      await store.save(
        'book',
        const ReadingPosition(chapterIndex: 1, charOffset: 700),
      );
      expect(SpUtil.getObject(key)!['charOffset'], 700);
    },
  );

  test('invalid saved JSON falls back to the persisted chapter', () async {
    await SpUtil.putString(
      PlatformReaderProgressStore.keyFor('book'),
      '{broken',
    );
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: _Books(Book(id: 'book', chapterIndex: 1)),
    );
    expect((await store.load('book'))?.chapterIndex, 1);
  });
}

class _Content implements NovelContentRepository {
  @override
  Future<List<ChapterTocEntry>> loadCatalog(Book book) async => [
    ChapterTocEntry(id: 'first', title: '第一章'),
    ChapterTocEntry(id: 'second', title: '第二章'),
  ];
  @override
  Future<String> loadChapter(Book book, ChapterTocEntry chapter) async => '正文';
}

class _Books extends BookRepository {
  _Books(this.book);
  final Book book;
  final saved = <int>[];
  int ensureCount = 0;
  @override
  Future<Book?> getById(String id) async => book;
  @override
  Future<void> ensureExists(Book book) async {
    ensureCount++;
  }

  @override
  Future<int> saveProgress({
    required String bookId,
    required int chapterIndex,
    required int pageIndex,
    double scrollOffset = 0,
    String? readingChapter,
  }) async {
    await Future<void>.delayed(Duration.zero);
    saved.add(chapterIndex);
    book.chapterIndex = chapterIndex;
    book.readingChapter = readingChapter ?? '';
    return 1;
  }
}
