import 'package:book/data/repositories/book_repository.dart';
import 'package:book/data/repositories/chapter_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_node.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/platform/html_text.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/novel_content_repository.dart';

class PlatformChapterLockedException extends PlatformApiException {
  PlatformChapterLockedException(this.chapter)
    : super(403, chapter.tip.isNotEmpty ? chapter.tip : '本章需要订阅后阅读');

  final PlatformChapterContent chapter;
}

/// 用平台 API 提供目录与正文，并复用本地 SQLite 缓存。
///
/// - 目录：每次进入阅读页先拉平台目录并同步（保留未变章节的正文缓存）；
///   网络失败时回退到本地已保存目录。
/// - 正文：共享缓存仅包含访客接口已确认可读的正文。登录后才可访问的正文
///   不落盘，避免退出登录、换账号或订阅过期后仍可通过本地缓存读取。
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
    // A formerly free chapter may have become paid, regardless of ownership.
    await _chapters.clearBodies([
      for (var i = 0; i < remote.length; i++)
        if (!remote[i].isFree) mapped[i].id,
    ]);
    final persisted = await _chapters.getToc(book.id);
    if (persisted.isEmpty) {
      throw StateError('目录保存失败：${book.name}');
    }
    return persisted;
  }

  @override
  Future<String> loadChapter(Book book, ChapterTocEntry chapter) async {
    final session = _ChapterSession.capture();
    _chapterId(book, chapter);
    final cached = await _chapters.getChapterCache(chapter.id);
    session.check();
    if (cached.body.trim().isNotEmpty) return cached.body;
    return _refreshChapter(book, chapter, session);
  }

  Future<String> refreshChapter(Book book, ChapterTocEntry chapter) =>
      _refreshChapter(book, chapter, _ChapterSession.capture());

  Future<String> _refreshChapter(
    Book book,
    ChapterTocEntry chapter,
    _ChapterSession session,
  ) async {
    final chapterId = _chapterId(book, chapter);
    // Neither bought/price nor missing catalog metadata prove public access.
    // Only an explicitly anonymous successful chapter response can be shared.
    PlatformChapterContent? guest;
    try {
      guest = await _api.chapter(chapterId, authToken: '');
    } on PlatformApiException catch (error) {
      session.check();
      if (error.code == 401 || error.code == 403) {
        await _chapters.clearBodies([chapter.id]);
      }
      if (session.token.isEmpty) rethrow;
    }
    session.check();
    if (guest != null) {
      _checkResponse(book, chapter, chapterId, guest);
      if (!guest.locked) {
        final body = _body(chapter, guest);
        await _chapters.updateBodies([ChapterNode(body, chapter.id)]);
        session.check();
        return body;
      }
      await _chapters.clearBodies([chapter.id]);
      session.check();
      if (session.token.isEmpty) throw PlatformChapterLockedException(guest);
    }

    final result = await _api.chapter(chapterId, authToken: session.token);
    session.check();
    _checkResponse(book, chapter, chapterId, result);
    if (result.locked) {
      throw PlatformChapterLockedException(result);
    }
    return _body(chapter, result);
  }

  String _body(ChapterTocEntry chapter, PlatformChapterContent result) {
    final body = htmlToPlainText(result.content);
    if (body.trim().isEmpty) {
      throw StateError('章节正文为空：${chapter.title}');
    }
    return body;
  }

  int _chapterId(Book book, ChapterTocEntry chapter) {
    final chapterId = int.tryParse(chapter.url.trim());
    if (chapterId == null ||
        chapterId <= 0 ||
        _bookId(book) == null ||
        chapter.id != PlatformConfig.chapterKey(book.id, chapterId)) {
      throw StateError('章节缺少有效 ID：${chapter.title}');
    }
    return chapterId;
  }

  void _checkResponse(
    Book book,
    ChapterTocEntry chapter,
    int chapterId,
    PlatformChapterContent result,
  ) {
    if (result.chapterId != chapterId || result.bookId != _bookId(book)) {
      throw StateError('章节不属于当前作品：${chapter.title}');
    }
  }

  int? _bookId(Book book) => PlatformConfig.bookIdOf(
    book.bookUrl.trim().isNotEmpty ? book.bookUrl : book.id,
  );
}

class _ChapterSession {
  _ChapterSession.capture()
    : token = PlatformSession.token,
      revision = PlatformSession.revision;

  final String token;
  final int revision;

  void check() {
    if (PlatformSession.revision != revision ||
        PlatformSession.token != token) {
      throw PlatformApiException(409, '登录状态已变化，请重新加载章节');
    }
  }
}
