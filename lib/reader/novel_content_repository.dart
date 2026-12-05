import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/platform/platform_content_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart' as reader;

/// Application-facing content boundary for the embedded reader.
///
/// The UI and the reader package only depend on this contract; the app
/// implementation is [PlatformContentRepository], backed by the novel platform
/// API.
abstract class NovelContentRepository {
  Future<List<ChapterTocEntry>> loadCatalog(Book book);

  Future<String> loadChapter(Book book, ChapterTocEntry chapter);
}

/// Reader-package source backed by one app [Book] and its content repository.
class PlatformBookSource extends reader.BookSource {
  PlatformBookSource({required this.book, required this.repository});

  final Book book;
  final NovelContentRepository repository;
  List<ChapterTocEntry>? _chapters;

  /// The last successfully loaded catalog. Empty until [loadManifest] works.
  List<ChapterTocEntry> get chapters =>
      _chapters == null ? const <ChapterTocEntry>[] : _chapters!;

  @override
  Future<reader.BookManifest> loadManifest() async {
    // Do not retain a failed Future/result: a transient network failure can be
    // retried by the reader on its next open.
    try {
      final loaded = await repository.loadCatalog(book);
      if (loaded.isEmpty) {
        throw StateError('目录为空：${book.name}');
      }
      _chapters = List<ChapterTocEntry>.unmodifiable(loaded);
      return reader.BookManifest(
        id: book.id,
        title: book.name,
        author: book.author,
        intro: book.description,
        coverColor: Colors.blueGrey,
        chapterTitles: [for (final chapter in _chapters!) chapter.title],
      );
    } catch (_) {
      _chapters = null;
      rethrow;
    }
  }

  @override
  Future<String> loadChapterBody(int chapterIndex) async {
    var catalog = _chapters;
    if (catalog == null) {
      await loadManifest();
      catalog = _chapters;
    }
    if (catalog == null || catalog.isEmpty) {
      throw StateError('目录为空：${book.name}');
    }
    if (chapterIndex < 0 || chapterIndex >= catalog.length) {
      throw RangeError.index(chapterIndex, catalog, 'chapterIndex');
    }
    return repository.loadChapter(book, catalog[chapterIndex]);
  }
}

/// App-wide content repository (platform API + local cache).
final novelContentRepositoryProvider = Provider<NovelContentRepository>(
  (ref) => PlatformContentRepository(),
);
