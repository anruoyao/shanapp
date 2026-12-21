import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';

/// Author-facing book metadata is distinct from the public reader's book card:
/// it includes works that have not yet passed moderation.
class PlatformAuthorBook {
  const PlatformAuthorBook({
    required this.id,
    required this.title,
    required this.categoryId,
    this.completed = false,
    this.author = '',
    this.description = '',
    this.cover = '',
    this.tags = '',
    this.editorName = '',
    this.chapterCount = 0,
    this.wordCount = 0,
    this.status = -1,
    this.updateTime = '',
    this.signed = false,
  });

  factory PlatformAuthorBook.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorBook(
        id: platformInt(json['id']),
        title: platformStr(json['title']),
        categoryId: platformInt(json['scode']),
        completed: platformBool(json['subtitle']),
        author: platformStr(json['author']),
        description: platformStr(json['description']),
        cover: _coverUrl(platformStr(json['ico'])),
        tags: json['tags'] is List
            ? (json['tags'] as List).map(platformStr).join(',')
            : platformStr(json['tags']),
        editorName: platformStr(json['editor_name']),
        chapterCount: platformInt(json['chapter_count']),
        wordCount: platformInt(json['word_count']),
        status: int.tryParse(platformStr(json['status'])) ?? -1,
        updateTime: platformStr(json['update_time']),
        signed: platformBool(json['signed']),
      );

  final int id;
  final String title;
  final int categoryId;
  final bool completed;
  final String author;
  final String description;
  final String cover;
  final String tags;
  final String editorName;
  final int chapterCount;
  final int wordCount;
  final int status;
  final String updateTime;
  final bool signed;

  String get statusLabel => switch (status) {
    0 => '未通过审核',
    1 => '已发布',
    2 => '待审核',
    _ => '未知状态',
  };
}

String _coverUrl(String value) {
  if (value.trim().isEmpty) return '';
  final uri = Uri.tryParse(value);
  if (uri == null) return '';
  return Uri.parse(PlatformConfig.webBase).resolveUri(uri).toString();
}

class PlatformAuthorCategory {
  const PlatformAuthorCategory({
    required this.id,
    required this.name,
    this.parentId = 0,
  });

  factory PlatformAuthorCategory.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorCategory(
        id: platformInt(json['id']),
        name: platformStr(json['name']),
        parentId: platformInt(json['parent_id']),
      );

  final int id;
  final String name;
  final int parentId;
}

class PlatformAuthorOverview {
  const PlatformAuthorOverview({
    required this.books,
    required this.categories,
    required this.bookCount,
    required this.chapterCount,
    required this.wordCount,
  });

  static PlatformAuthorOverview? tryParse(Object? value) {
    final json = platformMap(value);
    final books = _books(json['books']);
    final categories = json['categories'];
    final stats = json['stats'];
    if (books == null || categories is! List || stats is! Map) return null;
    final categoryList = platformMapList(
      categories,
    ).map(PlatformAuthorCategory.fromJson).toList(growable: false);
    if (categoryList.any((item) => item.id <= 0 || item.name.isEmpty) ||
        categoryList.map((item) => item.id).toSet().length !=
            categoryList.length) {
      return null;
    }
    final bookCount = platformInt(stats['book_count']);
    final chapterCount = platformInt(stats['chapter_count']);
    final wordCount = platformInt(stats['word_count']);
    if (bookCount < 0 || chapterCount < 0 || wordCount < 0) return null;
    return PlatformAuthorOverview(
      books: books,
      categories: categoryList,
      bookCount: bookCount,
      chapterCount: chapterCount,
      wordCount: wordCount,
    );
  }

  final List<PlatformAuthorBook> books;
  final List<PlatformAuthorCategory> categories;
  final int bookCount;
  final int chapterCount;
  final int wordCount;
}

List<PlatformAuthorBook>? _books(Object? value) {
  if (value is! List) return null;
  final books = platformMapList(
    value,
  ).map(PlatformAuthorBook.fromJson).toList(growable: false);
  if (books.any((book) => book.id <= 0 || book.title.trim().isEmpty) ||
      books.map((book) => book.id).toSet().length != books.length) {
    return null;
  }
  return books;
}

class PlatformAuthorChapter {
  const PlatformAuthorChapter({
    required this.id,
    required this.title,
    required this.status,
    this.words = 0,
    this.updateTime = '',
    this.scheduledAt = '',
    this.content,
    this.authorNote = '',
  });

  factory PlatformAuthorChapter.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorChapter(
        id: platformInt(json['id']),
        title: platformStr(json['title']),
        status: int.tryParse(platformStr(json['status'])) ?? -1,
        words: platformInt(json['words']),
        updateTime: platformStr(json['update_time']),
        scheduledAt: platformStr(json['scheduled_at']),
        content: json['content'] is String ? json['content'] as String : null,
        authorNote: platformStr(json['author_say']),
      );

  final int id;
  final String title;
  final int status;
  final int words;
  final String updateTime;
  final String scheduledAt;
  final String? content;
  final String authorNote;

  String get statusLabel => switch (status) {
    0 => '未通过审核',
    1 => '已发布',
    2 => '待审核',
    3 => '定时发布',
    4 => '未完成',
    _ => '未知状态',
  };
}

class PlatformAuthorWork {
  const PlatformAuthorWork({required this.book, required this.chapters});

  static PlatformAuthorWork? tryParse(Object? value, int bookId) {
    final json = platformMap(value);
    final book = PlatformAuthorBook.fromJson(json);
    if (book.id != bookId ||
        book.title.trim().isEmpty ||
        json['chapters'] is! List) {
      return null;
    }
    final chapters = platformMapList(
      json['chapters'],
    ).map(PlatformAuthorChapter.fromJson).toList(growable: false);
    if (chapters.any((chapter) => chapter.id <= 0 || chapter.status < 0) ||
        chapters.map((chapter) => chapter.id).toSet().length !=
            chapters.length) {
      return null;
    }
    return PlatformAuthorWork(book: book, chapters: chapters);
  }

  final PlatformAuthorBook book;
  final List<PlatformAuthorChapter> chapters;
}

class PlatformAuthorBookEdit {
  const PlatformAuthorBookEdit({
    this.bookId = 0,
    required this.title,
    required this.categoryId,
    required this.description,
    this.completed = false,
    this.tags = '',
  });

  final int bookId;
  final String title;
  final int categoryId;
  final String description;
  final bool completed;
  final String tags;

  Map<String, dynamic> toJson() => {
    if (bookId > 0) 'book_id': bookId,
    'title': title,
    'scode': categoryId,
    'description': description,
    'subtitle': completed ? 1 : 0,
    'tags': tags,
  };
}

class PlatformAuthorChapterEdit {
  const PlatformAuthorChapterEdit({
    required this.bookId,
    this.chapterId = 0,
    required this.title,
    required this.content,
    this.authorNote = '',
    this.scheduledAt,
  });

  final int bookId;
  final int chapterId;
  final String title;
  final String content;
  final String authorNote;
  final String? scheduledAt;

  Map<String, dynamic> toJson() => {
    'book_id': bookId,
    if (chapterId > 0) 'chapter_id': chapterId,
    'title': title,
    'content': content,
    'author_say': authorNote,
    if (scheduledAt != null) 'scheduled_at': scheduledAt,
  };
}
