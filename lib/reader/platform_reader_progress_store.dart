import 'dart:async';

import 'package:book/common/app_log.dart';
import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/event/event.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final readerBookRepositoryProvider = Provider<BookRepository>(
  (ref) => BookRepository.instance,
);

/// Keeps character-based reader anchors separate from the old page-index data.
/// SQLite still receives the chapter/title used by the existing shelf.
class PlatformReaderProgressStore extends ReaderProgressStore {
  PlatformReaderProgressStore({
    required this.source,
    BookRepository? books,
    this.onSaved,
    this.canSave,
  }) : _books = books ?? BookRepository.instance;

  final PlatformBookSource source;
  final BookRepository _books;
  final void Function(UpdateBookProcess progress)? onSaved;
  final bool Function()? canSave;
  Future<void> _pending = Future<void>.value();
  Object? _saveError;
  bool _loaded = false;
  bool enabled = true;

  static String keyFor(Object bookId) =>
      'reader_v2:progress:${Uri.encodeComponent(bookId.toString())}';

  @override
  Future<ReadingPosition?> load(Object bookId) async {
    if (bookId.toString() != source.book.id || source.chapters.isEmpty) {
      return null;
    }
    final persisted = await _books.getById(source.book.id);
    var chapterIndex = persisted?.chapterIndex ?? source.book.chapterIndex;
    var charOffset = 0;
    try {
      final data = SpUtil.getObject(keyFor(bookId));
      if (data != null) {
        final savedId = data['chapterId'];
        final mapped = source.chapters.indexWhere((c) => c.id == savedId);
        chapterIndex = mapped >= 0
            ? mapped
            : (data['chapterIndex'] as num?)?.toInt() ?? chapterIndex;
        // If the catalog no longer contains the chapter, resume at chapter start.
        if (mapped >= 0) {
          charOffset = (data['charOffset'] as num?)?.toInt() ?? 0;
        }
      }
    } on Object catch (error) {
      AppLog.w(
        'Reader',
        'invalid progress anchor; using shelf chapter',
        error: error,
      );
    }
    chapterIndex = chapterIndex.clamp(0, source.chapters.length - 1);
    _loaded = true;
    return ReadingPosition(
      chapterIndex: chapterIndex,
      charOffset: charOffset < 0 ? 0 : charOffset,
    );
  }

  @override
  Future<void> save(Object bookId, ReadingPosition position) {
    if (!enabled ||
        !_loaded ||
        canSave?.call() == false ||
        bookId.toString() != source.book.id) {
      return Future<void>.value();
    }
    final index = position.chapterIndex;
    if (index < 0 || index >= source.chapters.length) {
      return Future<void>.value();
    }
    final chapter = source.chapters[index];
    final offset = position.charOffset < 0 ? 0 : position.charOffset;
    // Capture immutable values before the async queue runs; page changes must
    // never mutate a pending write's position.
    final anchor = <String, Object>{
      'chapterId': chapter.id,
      'chapterIndex': index,
      'charOffset': offset,
    };
    final title = chapter.title;
    final book = source.book;
    final write = _pending.then((_) async {
      if (!enabled) return;
      await _books.ensureExists(book);
      final saved = await SpUtil.putObject(keyFor(bookId), anchor);
      if (!saved) throw StateError('无法保存阅读位置');
      await _books.saveProgress(
        bookId: book.id,
        chapterIndex: index,
        pageIndex: 0,
        scrollOffset: 0,
        readingChapter: title,
      );
      book
        ..chapterIndex = index
        ..pageIndex = 0
        ..scrollOffset = 0
        ..readingChapter = title;
      _saveError = null;
      onSaved?.call(UpdateBookProcess(book.id, index, 0, chapterName: title));
    });
    // BookReader saves from lifecycle/dispose without awaiting. Report failures
    // through flush rather than leaking an unhandled asynchronous exception.
    _pending = write.catchError((Object error, StackTrace stack) {
      _saveError = error;
      AppLog.e(
        'Reader',
        'progress save failed',
        error: error,
        stackTrace: stack,
      );
    });
    return _pending;
  }

  Future<void> flush() async {
    await _pending;
    final error = _saveError;
    if (error != null) throw StateError('阅读位置保存失败：$error');
  }
}
