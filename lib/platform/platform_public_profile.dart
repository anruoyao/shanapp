import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';

/// Only the fields rendered on the public WAP user profile, not `/me` data.
class PlatformPublicProfile {
  const PlatformPublicProfile({
    required this.userCode,
    required this.nickname,
    this.avatar = '',
    this.badges = const [],
    this.author,
    this.works = const PlatformPublicProfilePage<PlatformPublicWork>(),
    this.posts = const PlatformPublicProfilePage<PlatformPublicPost>(),
    this.reviews = const PlatformPublicProfilePage<PlatformPublicReview>(),
    this.paragraphs =
        const PlatformPublicProfilePage<PlatformPublicParagraph>(),
  });

  factory PlatformPublicProfile.fromJson(Map<String, dynamic> json) {
    final userCode = platformInt(json['ucode']);
    if (userCode < 1) throw const FormatException('无效的公开用户资料');
    final author = platformMap(json['author']);
    final nickname = _text(json['nickname']);
    return PlatformPublicProfile(
      userCode: userCode,
      nickname: nickname.isEmpty ? '书友' : nickname,
      avatar: _media(json['avatar']),
      badges: List.unmodifiable(_strings(json['badges']).toSet()),
      author: author.isEmpty ? null : PlatformPublicAuthor.fromJson(author),
      works: PlatformPublicProfilePage._parse(
        json['works'],
        PlatformPublicWork.fromJson,
        (item) => item.id > 0,
      ),
      posts: PlatformPublicProfilePage._parse(
        json['posts'],
        PlatformPublicPost.fromJson,
        (item) => item.id > 0,
      ),
      reviews: PlatformPublicProfilePage._parse(
        json['reviews'],
        PlatformPublicReview.fromJson,
        (item) => item.id > 0 && item.bookId > 0,
      ),
      paragraphs: PlatformPublicProfilePage._parse(
        json['paragraphs'],
        PlatformPublicParagraph.fromJson,
        (item) => item.bookId > 0 && item.chapterId > 0 && item.paragraph > 0,
      ),
    );
  }

  final int userCode;
  final String nickname;
  final String avatar;
  final List<String> badges;
  final PlatformPublicAuthor? author;
  final PlatformPublicProfilePage<PlatformPublicWork> works;
  final PlatformPublicProfilePage<PlatformPublicPost> posts;
  final PlatformPublicProfilePage<PlatformPublicReview> reviews;
  final PlatformPublicProfilePage<PlatformPublicParagraph> paragraphs;
}

class PlatformPublicAuthor {
  const PlatformPublicAuthor({this.title = '', this.bio = ''});

  factory PlatformPublicAuthor.fromJson(Map<String, dynamic> json) =>
      PlatformPublicAuthor(
        title: _text(json['title']),
        bio: _text(json['bio']),
      );

  final String title;
  final String bio;
}

class PlatformPublicProfilePage<T> {
  const PlatformPublicProfilePage({
    this.items = const [],
    this.page = 1,
    this.pageSize = 0,
    this.total = 0,
    this.hasMore = false,
  });

  static PlatformPublicProfilePage<T> _parse<T>(
    Object? raw,
    T Function(Map<String, dynamic>) parseItem,
    bool Function(T) isValid,
  ) {
    final json = platformMap(raw);
    final page = platformInt(json['page']);
    return PlatformPublicProfilePage<T>(
      items: List.unmodifiable(
        platformMapList(json['items']).map(parseItem).where(isValid),
      ),
      page: page > 0 ? page : 1,
      pageSize: _nonNegativeInt(json['pageSize']),
      total: _nonNegativeInt(json['total']),
      hasMore: platformBool(json['hasMore']),
    );
  }

  final List<T> items;
  final int page;
  final int pageSize;
  final int total;
  final bool hasMore;
}

class PlatformPublicWork {
  const PlatformPublicWork({
    required this.id,
    required this.title,
    this.cover = '',
    this.description = '',
    this.category = '',
    this.words = 0,
    this.finished = false,
  });

  factory PlatformPublicWork.fromJson(Map<String, dynamic> json) =>
      PlatformPublicWork(
        id: platformInt(json['id']),
        title: _text(json['title']),
        cover: _media(json['cover']),
        description: _text(json['description']),
        category: _text(json['category']),
        words: _nonNegativeInt(json['words']),
        finished: platformBool(json['finished']),
      );

  final int id;
  final String title;
  final String cover;
  final String description;
  final String category;
  final int words;
  final bool finished;
}

class PlatformPublicPost {
  const PlatformPublicPost({
    required this.id,
    required this.title,
    this.text = '',
    this.createdAt = '',
    this.pinned = false,
    this.featured = false,
    this.images = const [],
  });

  factory PlatformPublicPost.fromJson(Map<String, dynamic> json) =>
      PlatformPublicPost(
        id: platformInt(json['id']),
        title: json['title'] is String ? json['title'] as String : '',
        text: json['text'] is String ? json['text'] as String : '',
        createdAt: _text(json['created_at']),
        pinned: platformBool(json['is_pinned']),
        featured: platformBool(json['is_featured']),
        images: List.unmodifiable(
          _strings(
            json['images'],
          ).map(_media).where((url) => url.isNotEmpty).take(3),
        ),
      );

  final int id;
  final String title;
  final String text;
  final String createdAt;
  final bool pinned;
  final bool featured;
  final List<String> images;
}

class PlatformPublicReview {
  const PlatformPublicReview({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.text,
    this.createdAt = '',
  });

  factory PlatformPublicReview.fromJson(Map<String, dynamic> json) =>
      PlatformPublicReview(
        id: platformInt(json['id']),
        bookId: platformInt(json['book_id']),
        bookTitle: _text(json['book_title']),
        text: _text(json['text']),
        createdAt: _text(json['created_at']),
      );

  final int id;
  final int bookId;
  final String bookTitle;
  final String text;
  final String createdAt;
}

class PlatformPublicParagraph {
  const PlatformPublicParagraph({
    required this.chapterId,
    required this.paragraph,
    required this.chapterTitle,
    required this.bookId,
    required this.bookTitle,
    required this.text,
    this.createdAt = '',
  });

  factory PlatformPublicParagraph.fromJson(Map<String, dynamic> json) =>
      PlatformPublicParagraph(
        chapterId: platformInt(json['chapter_id']),
        paragraph: platformInt(json['paragraph']),
        chapterTitle: _text(json['chapter_title']),
        bookId: platformInt(json['book_id']),
        bookTitle: _text(json['book_title']),
        text: _text(json['text']),
        createdAt: _text(json['created_at']),
      );

  final int chapterId;
  final int paragraph;
  final String chapterTitle;
  final int bookId;
  final String bookTitle;
  final String text;
  final String createdAt;
}

String _text(Object? raw) => raw is String ? raw.trim() : '';

Iterable<String> _strings(Object? raw) => raw is List
    ? raw.whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty)
    : const [];

int _nonNegativeInt(Object? raw) {
  final value = platformInt(raw);
  return value > 0 ? value : 0;
}

String _media(Object? raw) {
  final url = PlatformConfig.resolveMediaUrl(_text(raw));
  return (Uri.tryParse(url)?.userInfo.isEmpty ?? false) ? url : '';
}
