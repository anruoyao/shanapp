import 'package:book/entity/book.dart';
import 'package:book/entity/book_character.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/entity/search_item.dart';
import 'package:book/platform/platform_book_support.dart';
import 'package:book/platform/platform_config.dart';

Map<String, dynamic> platformMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

List<Map<String, dynamic>> platformMapList(Object? value) => [
  for (final item in (value is List ? value : const [])) platformMap(item),
];

int platformInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String platformStr(Object? value) => value == null ? '' : value.toString();

bool platformBool(Object? value) =>
    value == true || value == 1 || value == '1' || value == 'true';

/// Shared App/Web reading anchor. Offset counts UTF-16 code units in the
/// canonical chapter body; chapter 0 is the title page.
class PlatformReadingProgress {
  const PlatformReadingProgress({
    required this.bookId,
    required this.chapterId,
    required this.offset,
    required this.updatedAt,
  });

  final int bookId;
  final int chapterId;
  final int offset;
  final int updatedAt;

  static PlatformReadingProgress? tryParse(Object? value, int bookId) {
    if (value is! Map || value['book_id'] != bookId) return null;
    final chapterId = value['chapter_id'];
    final offset = value['offset'];
    final updatedAt = value['updated_at'];
    if (chapterId is! int ||
        chapterId < 0 ||
        offset is! int ||
        offset < 0 ||
        (chapterId == 0 && offset != 0) ||
        updatedAt is! int ||
        updatedAt < 0) {
      return null;
    }
    return PlatformReadingProgress(
      bookId: bookId,
      chapterId: chapterId,
      offset: offset,
      updatedAt: updatedAt,
    );
  }

  Map<String, int> toJson() => {
    'book_id': bookId,
    'chapter_id': chapterId,
    'offset': offset,
    'updated_at': updatedAt,
  };
}

class PlatformReadingProgressResult {
  const PlatformReadingProgressResult({this.progress, this.deletedAt});

  final PlatformReadingProgress? progress;
  final int? deletedAt;
}

/// 书城 / 搜索 / 榜单通用书籍卡片。
class PlatformBook {
  PlatformBook({
    this.id = 0,
    this.title = '',
    this.author = '',
    this.cover = '',
    this.description = '',
    this.categoryId = 0,
    this.category = '',
    this.state = '',
    this.words = 0,
    this.updateTime = '',
    this.tags = const [],
    this.visits = 0,
    this.subscribeCount = 0,
    this.collectionCount = 0,
    this.recommendationCount = 0,
    this.rankValue = 0,
  });

  factory PlatformBook.fromJson(Map<String, dynamic> json) => PlatformBook(
    id: platformInt(json['id']),
    title: platformStr(json['title']),
    author: platformStr(json['author']),
    cover: platformStr(json['cover']),
    description: platformStr(json['description']),
    categoryId: platformInt(json['category_id']),
    category: platformStr(json['category']),
    state: platformStr(json['state']),
    words: platformInt(json['words']),
    updateTime: platformStr(json['update_time']),
    tags: [
      for (final tag
          in (json['tags'] is List ? json['tags'] as List : const []))
        platformStr(tag),
    ],
    visits: platformInt(json['visits']),
    subscribeCount: platformInt(json['subscribe_count']),
    collectionCount: platformInt(json['collection_count']),
    recommendationCount: platformInt(json['recommendation_count']),
    rankValue: platformInt(json['rank_metric']),
  );

  final int id;
  final String title;
  final String author;
  final String cover;
  final String description;
  final int categoryId;
  final String category;
  final String state;
  final int words;
  final String updateTime;
  final List<String> tags;
  final int visits;
  final int subscribeCount;
  final int collectionCount;
  final int recommendationCount;
  final int rankValue;

  SearchItem toSearchItem() => SearchItem(
    id: PlatformConfig.bookKey(id),
    name: title,
    author: author,
    coverUrl: cover,
    description: description,
    status: state,
    category: category,
    updatedAt: updateTime,
    sourceUrl: PlatformConfig.sourceUrl,
    bookUrl: '$id',
    sourceName: PlatformConfig.sourceName,
  );

  Book toBook({String latestChapter = ''}) => Book(
    id: PlatformConfig.bookKey(id),
    name: title,
    author: author,
    coverUrl: cover,
    category: category,
    status: state,
    description: description,
    latestChapter: latestChapter,
    updatedAt: updateTime,
    sourceUrl: PlatformConfig.sourceUrl,
    bookUrl: '$id',
    originName: PlatformConfig.sourceName,
  );
}

/// 书籍详情：卡片字段 + 章节 / 付费信息。
class PlatformBookDetail {
  PlatformBookDetail({
    required this.book,
    this.chapterCount = 0,
    this.firstChapter,
    this.latestChapter,
    this.paidBook = false,
    this.freeChapters = 0,
    this.chapterPrice = 0,
    this.fullPrice = 0,
    this.shelved = false,
    this.boughtFull = false,
    this.readChapterId = 0,
    this.signed = false,
    this.tags = const [],
    this.characters = const [],
    this.support,
    this.authorTitle = '',
    this.authorBio = '',
    this.authorBookCount = 0,
    this.authorBooks = const [],
    this.editorName = '',
    this.teamName = '',
  });

  factory PlatformBookDetail.fromJson(Map<String, dynamic> json) =>
      PlatformBookDetail(
        book: PlatformBook.fromJson(json),
        chapterCount: platformInt(json['chapter_count']),
        firstChapter: json['first_chapter'] == null
            ? null
            : PlatformChapterRef.fromJson(platformMap(json['first_chapter'])),
        latestChapter: json['latest_chapter'] == null
            ? null
            : PlatformChapterRef.fromJson(platformMap(json['latest_chapter'])),
        paidBook: platformBool(json['paid_book']),
        freeChapters: platformInt(json['free_chapters']),
        chapterPrice: platformInt(json['chapter_price']),
        fullPrice: platformInt(json['full_price']),
        shelved: platformBool(json['shelved']),
        boughtFull: platformBool(json['bought_full']),
        readChapterId: platformInt(json['read_chapter_id']),
        signed: platformBool(json['signed']),
        tags: [
          for (final tag
              in (json['tags'] is List ? json['tags'] as List : const []))
            platformStr(tag),
        ],
        characters: BookCharacter.listFromJson(json['characters']),
        support: PlatformBookSupport.tryParse(json['support']),
        authorTitle: platformStr(json['author_title']),
        authorBio: platformStr(json['author_bio']),
        authorBookCount: platformInt(json['author_book_count']),
        authorBooks: [
          for (final item in platformMapList(json['author_books']))
            PlatformBook.fromJson(item),
        ],
        editorName: platformStr(json['editor_name']),
        teamName: platformStr(json['team_name']),
      );

  final PlatformBook book;
  final int chapterCount;
  final PlatformChapterRef? firstChapter;
  final PlatformChapterRef? latestChapter;
  final bool paidBook;
  final int freeChapters;
  final int chapterPrice;
  final int fullPrice;
  final bool shelved;
  final bool boughtFull;
  final int readChapterId;
  final bool signed;
  final List<String> tags;
  final List<BookCharacter> characters;
  final PlatformBookSupport? support;
  final String authorTitle;
  final String authorBio;
  final int authorBookCount;
  final List<PlatformBook> authorBooks;
  final String editorName;
  final String teamName;

  BookInfo toBookInfo() => BookInfo(
    id: PlatformConfig.bookKey(book.id),
    name: book.title,
    author: book.author,
    coverUrl: book.cover,
    category: book.category,
    description: book.description,
    status: book.state,
    latestChapter: latestChapter?.title ?? '',
    updatedAt: book.updateTime,
    ratingCount: book.visits,
    words: book.words,
    subscribeCount: book.subscribeCount,
    collectionCount: book.collectionCount,
    recommendationCount: book.recommendationCount,
    chapterCount: chapterCount,
    paidBook: paidBook,
    signed: signed,
    tags: tags.isEmpty ? book.tags : tags,
    characters: characters,
    support: support,
    authorTitle: authorTitle,
    authorBio: authorBio,
    authorBookCount: authorBookCount,
    editorName: editorName,
    teamName: teamName,
    relatedBooks: authorBooks.map((item) => item.toBook()).toList(),
    sourceUrl: PlatformConfig.sourceUrl,
    bookUrl: '${book.id}',
    originName: PlatformConfig.sourceName,
  );
}

/// 简介 / 最新章节里的章节引用。
class PlatformChapterRef {
  PlatformChapterRef({
    this.chapterId = 0,
    this.title = '',
    this.updateTime = '',
  });

  factory PlatformChapterRef.fromJson(Map<String, dynamic> json) =>
      PlatformChapterRef(
        chapterId: platformInt(json['chapter_id']),
        title: platformStr(json['title']),
        updateTime: platformStr(json['update_time']),
      );

  final int chapterId;
  final String title;
  final String updateTime;
}

/// 书城首页。
class PlatformHome {
  const PlatformHome({
    this.channel = 'boy',
    this.categories = const [],
    this.categoryBooks = const [],
    this.banners = const [],
    this.bestsellers = const [],
    this.trend = const [],
    this.recommendations = const {},
    this.newBooks = const [],
    this.latest = const [],
  });

  factory PlatformHome.fromJson(Map<String, dynamic> json) => PlatformHome(
    channel: platformStr(json['channel']),
    categories: [
      for (final item in platformMapList(json['categories']))
        PlatformCategory.fromJson(item),
    ],
    categoryBooks: [
      for (final item in platformMapList(json['category_books']))
        PlatformCategoryShelf.fromJson(item),
    ],
    banners: _bookCards(json['banners']),
    bestsellers: _bookCards(json['bestsellers']),
    trend: _bookCards(json['trend']),
    recommendations: _bookShelves(json['recommendations']),
    newBooks: _bookCards(json['new_books']),
    latest: _bookCards(json['latest']),
  );

  final String channel;
  final List<PlatformCategory> categories;
  final List<PlatformCategoryShelf> categoryBooks;
  final List<PlatformBook> banners;
  final List<PlatformBook> bestsellers;
  final List<PlatformBook> trend;
  final Map<String, List<PlatformBook>> recommendations;
  final List<PlatformBook> newBooks;
  final List<PlatformBook> latest;
}

class PlatformCategoryStore {
  const PlatformCategoryStore({this.shelves = const {}});

  factory PlatformCategoryStore.fromJson(Map<String, dynamic> json) =>
      PlatformCategoryStore(shelves: _bookShelves(json['shelves']));

  final Map<String, List<PlatformBook>> shelves;
}

List<PlatformBook> _bookCards(Object? value) => [
  for (final item in platformMapList(value)) PlatformBook.fromJson(item),
];

Map<String, List<PlatformBook>> _bookShelves(Object? value) => {
  for (final entry in platformMap(value).entries)
    entry.key: _bookCards(entry.value),
};

/// 首页「分类强推」分组。
class PlatformCategoryShelf {
  PlatformCategoryShelf({
    this.categoryId = 0,
    this.category = '',
    this.books = const [],
  });

  factory PlatformCategoryShelf.fromJson(Map<String, dynamic> json) =>
      PlatformCategoryShelf(
        categoryId: platformInt(json['category_id']),
        category: platformStr(json['category']),
        books: [
          for (final item in platformMapList(json['books']))
            PlatformBook.fromJson(item),
        ],
      );

  final int categoryId;
  final String category;
  final List<PlatformBook> books;
}

/// 分类。
class PlatformCategory {
  PlatformCategory({
    this.id = 0,
    this.name = '',
    this.cover = '',
    this.bookCount = 0,
    this.channel = '',
  });

  factory PlatformCategory.fromJson(Map<String, dynamic> json) =>
      PlatformCategory(
        id: platformInt(json['id']),
        name: platformStr(json['name']),
        cover: platformStr(json['cover']),
        bookCount: platformInt(json['book_count']),
        channel: platformStr(json['channel']),
      );

  final int id;
  final String name;
  final String cover;
  final int bookCount;
  final String channel;
}

/// 分页书籍列表（书城 / 搜索共用）。
class PlatformBookPage {
  PlatformBookPage({
    this.list = const [],
    this.total = 0,
    this.page = 1,
    this.pages = 1,
    this.pageSize = 20,
  });

  factory PlatformBookPage.fromJson(Map<String, dynamic> json) =>
      PlatformBookPage(
        list: [
          for (final item in platformMapList(json['list']))
            PlatformBook.fromJson(item),
        ],
        total: platformInt(json['total']),
        page: platformInt(json['page']) == 0 ? 1 : platformInt(json['page']),
        pages: platformInt(json['pages']) == 0 ? 1 : platformInt(json['pages']),
        pageSize: platformInt(json['page_size']),
      );

  final List<PlatformBook> list;
  final int total;
  final int page;
  final int pages;
  final int pageSize;
}

/// 目录章节。
class PlatformChapter {
  PlatformChapter({
    this.id = 0,
    this.title = '',
    this.index = 0,
    this.isFree = true,
    this.bought = false,
    this.reason = '',
    this.words = 0,
    this.updateTime = '',
  });

  factory PlatformChapter.fromJson(Map<String, dynamic> json) =>
      PlatformChapter(
        id: int.tryParse(platformStr(json['id'])) ?? 0,
        title: platformStr(json['title']),
        index: platformInt(json['index']),
        isFree: json['is_free'] == null || platformBool(json['is_free']),
        bought: platformBool(json['bought']),
        reason: platformStr(json['reason']),
        words: platformInt(json['words'] ?? json['word_count']),
        updateTime: platformStr(json['update_time']),
      );

  final int id;
  final String title;
  final int index;
  final bool isFree;
  final bool bought;
  final String reason;

  /// Older catalog responses omit the count; 0 means unavailable.
  final int words;
  final String updateTime;
}

/// 目录分页响应。
class PlatformCatalogPage {
  PlatformCatalogPage({
    this.bookId = 0,
    this.title = '',
    this.list = const [],
    this.total = 0,
    this.page = 1,
    this.pages = 1,
    this.pageSize = 200,
    this.chapterPrice = 0,
  });

  factory PlatformCatalogPage.fromJson(Map<String, dynamic> json) =>
      PlatformCatalogPage(
        bookId: platformInt(json['book_id']),
        title: platformStr(json['title']),
        list: [
          for (final item in platformMapList(json['list']))
            PlatformChapter.fromJson(item),
        ],
        total: platformInt(json['total']),
        page: platformInt(json['page']) == 0 ? 1 : platformInt(json['page']),
        pages: platformInt(json['pages']) == 0 ? 1 : platformInt(json['pages']),
        pageSize: platformInt(json['page_size']),
        chapterPrice: platformInt(json['chapter_price']),
      );

  final int bookId;
  final String title;
  final List<PlatformChapter> list;
  final int total;
  final int page;
  final int pages;
  final int pageSize;
  final int chapterPrice;
}

/// 章节正文。
class PlatformChapterContent {
  PlatformChapterContent({
    this.bookId = 0,
    this.bookTitle = '',
    this.chapterId = 0,
    this.chapterTitle = '',
    this.content = '',
    this.locked = false,
    this.reason = '',
    this.tip = '',
    this.bought = false,
    this.price = 0,
    this.balance = 0,
    this.prevChapterId = 0,
    this.nextChapterId = 0,
    this.updateTime = '',
  });

  factory PlatformChapterContent.fromJson(Map<String, dynamic> json) =>
      PlatformChapterContent(
        bookId: platformInt(json['book_id']),
        bookTitle: platformStr(json['book_title']),
        chapterId: platformInt(json['chapter_id']),
        chapterTitle: platformStr(json['chapter_title']),
        content: platformStr(json['content']),
        locked: platformBool(json['locked']),
        reason: platformStr(json['reason']),
        tip: platformStr(json['tip']),
        bought: platformBool(json['bought']),
        price: platformInt(json['price']),
        balance: platformInt(json['balance']),
        prevChapterId: platformInt(json['prev_chapter_id']),
        nextChapterId: platformInt(json['next_chapter_id']),
        updateTime: platformStr(json['update_time']),
      );

  final int bookId;
  final String bookTitle;
  final int chapterId;
  final String chapterTitle;
  final String content;
  final bool locked;
  final String reason;
  final String tip;
  final bool bought;
  final int price;
  final int balance;
  final int prevChapterId;
  final int nextChapterId;
  final String updateTime;
}

/// 登录用户。
class PlatformUser {
  PlatformUser({
    this.id = 0,
    this.ucode = 0,
    this.username = '',
    this.nickname = '',
    this.avatar = '',
    this.group = '',
    this.jinbi = 0,
    this.score = 0,
    this.sign = 0,
    this.accountValidUntil = '',
    this.vipCard = 0,
    this.vipCardUntil = '',
    this.buyCount = 0,
    this.createdAt = '',
  });

  factory PlatformUser.fromJson(Map<String, dynamic> json) => PlatformUser(
    id: platformInt(json['id']),
    ucode: platformInt(json['ucode']),
    username: platformStr(json['username']),
    nickname: platformStr(json['nickname']),
    avatar: platformStr(json['avatar']),
    group: platformStr(json['group']),
    jinbi: platformInt(json['jinbi']),
    score: platformInt(json['score']),
    sign: platformInt(json['sign']),
    accountValidUntil: platformStr(json['account_valid_until']),
    vipCard: platformInt(json['vip_card']),
    vipCardUntil: platformStr(json['vip_card_until']),
    buyCount: platformInt(json['buy_count']),
    createdAt: platformStr(json['created_at']),
  );

  final int id;
  final int ucode;
  final String username;
  final String nickname;
  final String avatar;
  final String group;
  final int jinbi;
  final int score;
  final int sign;
  final String accountValidUntil;
  final int vipCard;
  final String vipCardUntil;
  final int buyCount;
  final String createdAt;

  String get displayName => nickname.isNotEmpty ? nickname : username;

  Map<String, dynamic> toJson() => {
    'id': id,
    'ucode': ucode,
    'username': username,
    'nickname': nickname,
    'avatar': avatar,
    'group': group,
    'jinbi': jinbi,
    'score': score,
    'sign': sign,
    'account_valid_until': accountValidUntil,
    'vip_card': vipCard,
    'vip_card_until': vipCardUntil,
    'buy_count': buyCount,
    'created_at': createdAt,
  };
}

/// 登录 / 注册结果：成功时带 Token；待审核时只有 need_verify。
class PlatformAuthResult {
  PlatformAuthResult({this.user, this.token = '', this.needVerify = false});

  final PlatformUser? user;
  final String token;
  final bool needVerify;

  bool get success => token.isNotEmpty && user != null;
}

/// 后台发布的 App 版本信息。
class PlatformAppVersion {
  PlatformAppVersion({
    this.id = 0,
    this.versionName = '',
    this.versionCode = 0,
    this.downloadUrl = '',
    this.changelog = '',
    this.forceUpdate = false,
    this.publishTime = '',
  });

  factory PlatformAppVersion.fromJson(Map<String, dynamic> json) =>
      PlatformAppVersion(
        id: platformInt(json['id']),
        versionName: platformStr(json['version_name']),
        versionCode: platformInt(json['version_code']),
        downloadUrl: platformStr(json['download_url']),
        changelog: platformStr(json['changelog']),
        forceUpdate: platformBool(json['force_update']),
        publishTime: platformStr(json['publish_time']),
      );

  final int id;
  final String versionName;
  final int versionCode;
  final String downloadUrl;
  final String changelog;
  final bool forceUpdate;
  final String publishTime;
}
