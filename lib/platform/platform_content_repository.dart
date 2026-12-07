import 'package:book/data/repositories/book_repository.dart';
import 'package:book/data/repositories/chapter_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_node.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/platform/html_text.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/reader/novel_content_repository.dart';

/// 用平台 API 提供目录与正文，并复用本地 SQLite 缓存。
///
/// - 目录：每次进入阅读页先拉平台目录并同步（保留未变章节的正文缓存）；
///   网络失败时回退到本地已保存目录。
/// - 正文：优先本地缓存；未缓存才请求平台，成功后写入缓存。
///   付费锁定章节不会写入缓存，而是抛出可展示的错误信息。
class PlatformContentRepository implements NovelContentRepository {
  PlatformContentRepository({
    PlatformApi? api,
    BookRepository? books,
    ChapterRepository? chapters,
  }) : _api = api ?? PlatformApi.instance,
       _books = books ?? BookRepository.instance,
       _chapters = chapters ?? ChapterRepository.instance;

  final PlatformApi _api;
  final BookRepository _books;
  final ChapterRepository _chapters;

  @override
  Future<List<ChapterTocEntry>> loadCatalog(Book book) async {
    final bookId = _bookId(book);
    if (bookId == null) {
      throw StateError('平台书籍缺少有效 ID：${book.id}');
    }
    final cached = await _chapters.getToc(book.id);

    List<PlatformChapter> remote;
    try {
      remote = await _api.allChapters(bookId);
    } on PlatformApiException {
      if (cached.isNotEmpty) return cached;
      rethrow;
    }
    if (remote.isEmpty) {
      if (cached.isNotEmpty) return cached;
      throw StateError('目录为空：${book.name}');
    }

    final mapped = <ChapterTocEntry>[
      for (var i = 0; i < remote.length; i++)
        ChapterTocEntry(
          id: PlatformConfig.chapterKey(book.id, remote[i].id),
          title: remote[i].title,
          url: '${remote[i].id}',
          hasBody: false,
          ord: i,
        ),
    ];
    await _books.ensureExists(book);
    await _chapters.syncToc(mapped, book.id, sourceUrl: book.sourceUrl);
    final persisted = await _chapters.getToc(book.id);
    if (persisted.isEmpty) {
      throw StateError('目录保存失败：${book.name}');
    }
    return persisted;
  }

  @override
  Future<String> loadChapter(Book book, ChapterTocEntry chapter) async {
    final cached = await _chapters.getChapterCache(chapter.id);
    if (cached.body.trim().isNotEmpty) return cached.body;
    return refreshChapter(book, chapter);
  }

  Future<String> refreshChapter(Book book, ChapterTocEntry chapter) async {
    final chapterId = int.tryParse(chapter.url.trim());
    if (chapterId == null) {
      throw StateError('章节缺少有效 ID：${chapter.title}');
    }
    final result = await _api.chapter(chapterId);
    final bookId = _bookId(book);
    if (bookId != null && result.bookId != bookId) {
      throw StateError('章节不属于当前作品：${chapter.title}');
    }
    if (result.locked) {
      throw PlatformApiException(
        403,
        result.tip.isNotEmpty ? result.tip : '本章需要订阅后阅读',
      );
    }

    final body = htmlToPlainText(result.content);
    if (body.trim().isEmpty) {
      throw StateError('章节正文为空：${chapter.title}');
    }
    await _chapters.updateBodies([ChapterNode(body, chapter.id)]);
    return body;
  }

  int? _bookId(Book book) => PlatformConfig.bookIdOf(
    book.bookUrl.trim().isNotEmpty ? book.bookUrl : book.id,
  );
}
