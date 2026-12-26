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
    this.contractStatus = 'unknown',
    this.appChannel = 0,
    this.characters = const [],
    this.charactersRevision = 0,
    this.charactersAvailable = true,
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
        contractStatus: json['contract_status'] == null
            ? 'unknown'
            : platformStr(json['contract_status']),
        appChannel: platformInt(json['app_channel']),
        characters: _authorCharacterNames(json['characters']),
        charactersRevision: platformInt(json['characters_revision']),
        charactersAvailable: json.containsKey('characters_available')
            ? platformBool(json['characters_available'])
            : true,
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
  final String contractStatus;

  bool get canEdit =>
      status != 2 && (contractStatus == 'none' || contractStatus == 'rejected');

  bool get canDelete =>
      contractStatus == 'none' || contractStatus == 'rejected';

  String get editLockReason {
    if (status == 2) return '作品正在审核，暂时不能修改';
    return switch (contractStatus) {
      'pending_editor' || 'pending_author' => '作品签约流程处理中，暂时不能修改',
      'signed' || 'legacy_signed' => '已签约作品不可修改书籍信息',
      'cancelled' => '已签约约定尚未解除，暂时不能修改',
      'none' || 'rejected' => '',
      _ => '无法确认作品签约状态，请刷新后重试',
    };
  }

  String get deleteLockReason {
    if (canDelete) return '';
    return switch (contractStatus) {
      'pending_editor' || 'pending_author' => '签约流程处理中，暂时不能删除',
      'signed' || 'legacy_signed' || 'cancelled' => '存在有效或待处理签约约定，不能删除',
      _ => '无法确认作品签约状态，请刷新后重试',
    };
  }

  /// Target audience: 1 = 男频, 2 = 女频. Zero means the legacy row has no
  /// audience yet and the editor requires the author to choose one.
  final int appChannel;
  final List<String> characters;
  final int charactersRevision;
  final bool charactersAvailable;

  String get statusLabel => switch (status) {
    0 => '未通过审核',
    1 => '已发布',
    2 => '待审核',
    _ => '未知状态',
  };

  String get contractStatusLabel {
    if (signed ||
        contractStatus == 'signed' ||
        contractStatus == 'legacy_signed') {
      return '已签约';
    }
    return switch (contractStatus) {
      'none' => '未签约',
      'pending_editor' => '等待编辑确认',
      'pending_author' => '等待作者确认',
      'cancelled' => '签约已取消',
      'rejected' => '签约未通过',
      _ => '签约状态未知',
    };
  }
}

List<String> _authorCharacterNames(Object? value) {
  if (value is! List) return const [];
  return [
    for (final row in value)
      if (row is String && row.trim().isNotEmpty)
        row.trim()
      else if (row is Map && platformStr(row['name']).trim().isNotEmpty)
        platformStr(row['name']).trim(),
  ];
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

/// A server-synchronised draft for a not-yet-created chapter.
class PlatformAuthorChapterDraft {
  const PlatformAuthorChapterDraft({
    required this.id,
    required this.accountId,
    required this.bookId,
    required this.createKey,
    required this.title,
    required this.content,
    required this.authorNote,
    required this.muted,
    required this.revision,
    required this.updatedAtMs,
  });

  static PlatformAuthorChapterDraft? tryParse(Object? value) {
    if (value is! Map) return null;
    final json = platformMap(value);
    final id = platformInt(json['id']);
    final accountId = platformInt(json['account_id']);
    final bookId = platformInt(json['book_id']);
    final createKey = platformStr(json['create_key']);
    final title = platformStr(json['title']);
    final content = json['content'];
    final revision = platformInt(json['revision']);
    if (id <= 0 ||
        accountId <= 0 ||
        bookId <= 0 ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(createKey) ||
        title.trim().isEmpty ||
        content is! String ||
        content.trim().isEmpty ||
        revision <= 0) {
      return null;
    }
    return PlatformAuthorChapterDraft(
      id: id,
      accountId: accountId,
      bookId: bookId,
      createKey: createKey,
      title: title,
      content: content,
      authorNote: platformStr(json['author_say']),
      muted: platformBool(json['picker_muted']),
      revision: revision,
      updatedAtMs: platformInt(json['updated_at_ms']),
    );
  }

  final int id;
  final int accountId;
  final int bookId;
  final String createKey;
  final String title;
  final String content;
  final String authorNote;
  final bool muted;
  final int revision;
  final int updatedAtMs;
}

class PlatformAuthorWork {
  const PlatformAuthorWork({
    required this.book,
    required this.chapters,
    this.chapterNextBefore,
  });

  static PlatformAuthorWork? tryParse(
    Object? value,
    int bookId, {
    bool includeChapters = true,
  }) {
    final json = platformMap(value);
    final book = PlatformAuthorBook.fromJson(json);
    if (book.id != bookId || book.title.trim().isEmpty) return null;
    if (!includeChapters) {
      // An older server can still send the full list. Leave it unparsed.
      return PlatformAuthorWork(book: book, chapters: const []);
    }
    if (json['chapters'] is! List) return null;
    final chapters = platformMapList(
      json['chapters'],
    ).map(PlatformAuthorChapter.fromJson).toList(growable: false);
    if (chapters.any((chapter) => chapter.id <= 0 || chapter.status < 0) ||
        chapters.map((chapter) => chapter.id).toSet().length !=
            chapters.length) {
      return null;
    }
    final next = platformInt(json['chapter_next_before']);
    return PlatformAuthorWork(
      book: book,
      chapters: chapters,
      chapterNextBefore: next > 0 ? next : null,
    );
  }

  final PlatformAuthorBook book;
  final List<PlatformAuthorChapter> chapters;
  final int? chapterNextBefore;
}

class PlatformAuthorBookEdit {
  const PlatformAuthorBookEdit({
    this.bookId = 0,
    required this.title,
    required this.categoryId,
    required this.description,
    this.completed = false,
    this.tags = '',
    this.appChannel = 0,
    this.characters,
    this.charactersRevision,
  });

  final int bookId;
  final String title;
  final int categoryId;
  final String description;
  final bool completed;
  final String tags;
  final int appChannel;
  final List<String>? characters;
  final int? charactersRevision;

  Map<String, dynamic> toJson() => {
    if (bookId > 0) 'book_id': bookId,
    'title': title,
    'scode': categoryId,
    'description': description,
    'subtitle': completed ? 1 : 0,
    'tags': tags,
    if (appChannel == 1 || appChannel == 2) 'app_channel': appChannel,
    if (characters != null) 'characters': characters,
    if (charactersRevision != null) 'characters_revision': charactersRevision,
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
    this.draftCreateKey,
    this.draftRevision = 0,
  });

  final int bookId;
  final int chapterId;
  final String title;
  final String content;
  final String authorNote;
  final String? scheduledAt;
  final String? draftCreateKey;
  final int draftRevision;

  Map<String, dynamic> toJson() => {
    'book_id': bookId,
    if (chapterId > 0) 'chapter_id': chapterId,
    'title': title,
    'content': content,
    'author_say': authorNote,
    if (scheduledAt != null) 'scheduled_at': scheduledAt,
    if (chapterId == 0 && draftCreateKey != null)
      'draft_create_key': draftCreateKey,
    if (chapterId == 0 && draftCreateKey != null)
      'draft_revision': draftRevision,
  };
}

/// One day in the author's writing calendar.
class PlatformAuthorCalendarDay {
  const PlatformAuthorCalendarDay({
    required this.date,
    this.words = 0,
    this.chapters = 0,
  });

  factory PlatformAuthorCalendarDay.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorCalendarDay(
        date: platformStr(json['date']),
        words: platformInt(json['words']),
        chapters: platformInt(json['chapters']),
      );

  final String date;
  final int words;
  final int chapters;
}

/// Calendar response used by the writing streak view.
class PlatformAuthorCalendar {
  const PlatformAuthorCalendar({
    required this.month,
    required this.days,
    this.totalWords = 0,
    this.totalChapters = 0,
    this.writingDays = 0,
    this.available = true,
    this.reason = '',
  });

  static PlatformAuthorCalendar? tryParse(Object? value) {
    final json = platformMap(value);
    final month = platformStr(json['month']);
    final rawDays = json['days'];
    if (month.isEmpty || rawDays is! List) return null;
    final days = platformMapList(rawDays)
        .map(PlatformAuthorCalendarDay.fromJson)
        .where(
          (day) => day.date.isNotEmpty && day.words >= 0 && day.chapters >= 0,
        )
        .toList(growable: false);
    return PlatformAuthorCalendar(
      month: month,
      days: days,
      totalWords: platformInt(json['total_words']),
      totalChapters: platformInt(json['total_chapters']),
      writingDays: platformInt(json['writing_days']),
      available: json['available'] == null || platformBool(json['available']),
      reason: platformStr(json['reason']),
    );
  }

  final String month;
  final List<PlatformAuthorCalendarDay> days;
  final int totalWords;
  final int totalChapters;
  final int writingDays;
  final bool available;
  final String reason;
}

num _platformNum(Object? value) {
  if (value is num) return value;
  return num.tryParse(value?.toString() ?? '') ?? 0;
}

class PlatformAuthorMetricSummary {
  const PlatformAuthorMetricSummary({
    this.readers = 0,
    this.visitors = 0,
    this.comments = 0,
    this.favorites = 0,
    this.revenue = 0,
  });

  factory PlatformAuthorMetricSummary.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorMetricSummary(
        readers: platformInt(json['readers']),
        visitors: platformInt(json['visitors']),
        comments: platformInt(json['comments']),
        favorites: platformInt(json['favorites']),
        revenue: _platformNum(json['revenue']),
      );

  final int readers;
  final int visitors;
  final int comments;
  final int favorites;
  final num revenue;
}

class PlatformAuthorMetricPoint {
  const PlatformAuthorMetricPoint({
    required this.date,
    this.readers = 0,
    this.visitors = 0,
    this.comments = 0,
    this.revenue = 0,
  });

  factory PlatformAuthorMetricPoint.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorMetricPoint(
        date: platformStr(json['date']),
        readers: platformInt(json['readers']),
        visitors: platformInt(json['visitors']),
        comments: platformInt(json['comments']),
        revenue: _platformNum(json['revenue']),
      );

  final String date;
  final int readers;
  final int visitors;
  final int comments;
  final num revenue;
}

class PlatformAuthorAvailability {
  const PlatformAuthorAvailability({this.available = true, this.reason = ''});

  factory PlatformAuthorAvailability.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorAvailability(
        available: json['available'] == null || platformBool(json['available']),
        reason: platformStr(json['reason']),
      );

  final bool available;
  final String reason;
}

class PlatformAuthorMetrics {
  const PlatformAuthorMetrics({
    required this.bookId,
    required this.range,
    required this.summary,
    required this.series,
    this.available = true,
    this.reason = '',
    this.availability = const <String, PlatformAuthorAvailability>{},
  });

  static PlatformAuthorMetrics? tryParse(Object? value, int bookId) {
    final json = platformMap(value);
    final summary = json['summary'];
    final series = json['series'];
    final responseBookId = platformInt(json['book_id']);
    final range = platformStr(json['range']);
    if (responseBookId != bookId ||
        range.isEmpty ||
        summary is! Map ||
        series is! List) {
      return null;
    }
    final availability = <String, PlatformAuthorAvailability>{};
    final rawAvailability = json['availability'];
    if (rawAvailability is Map) {
      for (final entry in rawAvailability.entries) {
        if (entry.key is String && entry.value is Map) {
          availability[entry.key as String] =
              PlatformAuthorAvailability.fromJson(platformMap(entry.value));
        }
      }
    }
    return PlatformAuthorMetrics(
      bookId: responseBookId,
      range: range,
      summary: PlatformAuthorMetricSummary.fromJson(platformMap(summary)),
      series: platformMapList(series)
          .map(PlatformAuthorMetricPoint.fromJson)
          .where((point) => point.date.isNotEmpty)
          .toList(growable: false),
      available: json['available'] == null || platformBool(json['available']),
      reason: platformStr(json['reason']),
      availability: availability,
    );
  }

  final int bookId;
  final String range;
  final PlatformAuthorMetricSummary summary;
  final List<PlatformAuthorMetricPoint> series;
  final bool available;
  final String reason;
  final Map<String, PlatformAuthorAvailability> availability;
}

class PlatformAuthorEarningsDay {
  const PlatformAuthorEarningsDay({
    required this.date,
    this.reading = 0,
    this.interaction = 0,
    this.total = 0,
  });

  factory PlatformAuthorEarningsDay.fromJson(Map<String, dynamic> json) =>
      PlatformAuthorEarningsDay(
        date: platformStr(json['date']),
        reading: _platformNum(json['reading']),
        interaction: _platformNum(json['interaction']),
        total: _platformNum(json['total']),
      );

  final String date;
  final num reading;
  final num interaction;
  final num total;
}

class PlatformAuthorEarnings {
  const PlatformAuthorEarnings({
    required this.bookId,
    required this.month,
    required this.total,
    required this.reading,
    required this.interaction,
    required this.days,
    this.available = true,
    this.reason = '',
    this.readingAvailable = true,
    this.interactionAvailable = true,
  });

  static PlatformAuthorEarnings? tryParse(Object? value, int bookId) {
    final json = platformMap(value);
    final days = json['days'];
    final responseBookId = platformInt(json['book_id']);
    final month = platformStr(json['month']);
    if (responseBookId != bookId || month.isEmpty || days is! List) return null;
    final availability = platformMap(json['availability']);
    final readingAvailability = platformMap(availability['reading']);
    final interactionAvailability = platformMap(availability['interaction']);
    return PlatformAuthorEarnings(
      bookId: responseBookId,
      month: month,
      total: _platformNum(json['total']),
      reading: _platformNum(json['reading']),
      interaction: _platformNum(json['interaction']),
      days: platformMapList(days)
          .map(PlatformAuthorEarningsDay.fromJson)
          .where((day) => day.date.isNotEmpty)
          .toList(growable: false),
      available: json['available'] == null || platformBool(json['available']),
      reason: platformStr(json['reason']),
      readingAvailable: readingAvailability['available'] == null
          ? json['available'] == null || platformBool(json['available'])
          : platformBool(readingAvailability['available']),
      interactionAvailable: interactionAvailability['available'] == null
          ? json['available'] == null || platformBool(json['available'])
          : platformBool(interactionAvailability['available']),
    );
  }

  final int bookId;
  final String month;
  final num total;
  final num reading;
  final num interaction;
  final List<PlatformAuthorEarningsDay> days;
  final bool available;
  final String reason;
  final bool readingAvailable;
  final bool interactionAvailable;
}

/// A platform inbox message. IDs are kept as strings so both integer and UUID
/// server identifiers can be rendered and acknowledged without truncation.
class PlatformMessage {
  const PlatformMessage({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    required this.read,
    required this.targetUrl,
    this.actorId = 0,
    this.nickname = '',
    this.headpic = '',
    this.ucode = 0,
    this.targetType = '',
    this.targetId = '',
    this.referenceType = '',
    this.referenceId = '',
    this.readAt = '',
    this.actionText = '',
    this.excerpt = '',
    this.url = '',
  });

  factory PlatformMessage.fromJson(
    Map<String, dynamic> json,
  ) => PlatformMessage(
    id: platformStr(json['id']),
    title: platformStr(json['title']),
    body: platformStr(json['body']),
    type: platformStr(json['type']),
    createdAt: platformStr(json['created_at']),
    read: platformBool(json['read']) || platformStr(json['read_at']).isNotEmpty,
    targetUrl: platformStr(json['target_url']),
    actorId: platformInt(json['actor_id']),
    nickname: platformStr(json['nickname']),
    headpic: platformStr(json['headpic']),
    ucode: platformInt(json['ucode']),
    targetType: platformStr(json['target_type']),
    targetId: platformStr(json['target_id']),
    referenceType: platformStr(json['reference_type']),
    referenceId: platformStr(json['reference_id']),
    readAt: platformStr(json['read_at']),
    actionText: platformStr(json['action_text']),
    excerpt: platformStr(json['excerpt']),
    url: platformStr(json['url']),
  );

  final String id;
  final String title;
  final String body;
  final String type;
  final String createdAt;
  final bool read;
  final String targetUrl;
  final int actorId;
  final String nickname;
  final String headpic;
  final int ucode;
  final String targetType;
  final String targetId;
  final String referenceType;
  final String referenceId;
  final String readAt;
  final String actionText;
  final String excerpt;
  final String url;
}

class PlatformMessageCounts {
  const PlatformMessageCounts({
    this.all = 0,
    this.likes = 0,
    this.comments = 0,
    this.follows = 0,
    this.system = 0,
    this.community = 0,
  });

  factory PlatformMessageCounts.fromJson(Map<String, dynamic> json) =>
      PlatformMessageCounts(
        all: platformInt(json['all']),
        likes: platformInt(json['likes']),
        comments: platformInt(json['comments']),
        follows: platformInt(json['follows']),
        system: platformInt(json['system']),
        community: platformInt(json['community']),
      );

  final int all;
  final int likes;
  final int comments;
  final int follows;
  final int system;
  final int community;
}

class PlatformMessagePage {
  const PlatformMessagePage({
    required this.items,
    required this.next,
    required this.unreadCount,
    required this.counts,
  });

  static PlatformMessagePage? tryParse(Object? value) {
    final json = platformMap(value);
    if (json['items'] is! List) return null;
    return PlatformMessagePage(
      items: platformMapList(json['items'])
          .map(PlatformMessage.fromJson)
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false),
      next: json['next'] == null ? null : platformStr(json['next']),
      unreadCount: platformInt(json['unread_count']),
      // WAP currently returns only {all: unread}; an absent counts object is
      // also valid and leaves the category badges at zero.
      counts: PlatformMessageCounts.fromJson(platformMap(json['counts'])),
    );
  }

  final List<PlatformMessage> items;
  final String? next;
  final int unreadCount;
  final PlatformMessageCounts counts;
}
