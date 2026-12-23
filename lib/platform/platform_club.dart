import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';

abstract final class PlatformClubUploadLimits {
  static const maxImages = 9;
  static const maxImageBytes = 5 * 1024 * 1024;
  static const maxTotalBytes = 30 * 1024 * 1024;
}

class PlatformClubLikeState {
  const PlatformClubLikeState({required this.liked, required this.count});

  final bool liked;
  final int count;
}

/// 书友圈中关联的作品。
class PlatformClubBook {
  PlatformClubBook({
    this.id = 0,
    this.title = '',
    this.author = '',
    this.cover = '',
    this.available = true,
  });

  factory PlatformClubBook.fromJson(Map<String, dynamic> json) =>
      PlatformClubBook(
        id: platformInt(json['id']),
        title: platformStr(json['title']),
        author: platformStr(json['author']),
        cover: _clubCoverUrl(json),
        available: json['available'] == null || platformBool(json['available']),
      );

  final int id;
  final String title;
  final String author;
  final String cover;
  final bool available;
}

/// 书友圈作者的公共展示信息。
class PlatformClubAuthor {
  const PlatformClubAuthor({
    this.id = 0,
    this.userCode = 0,
    this.nickname = '书友',
    this.avatar = '',
  });

  factory PlatformClubAuthor.fromJson(Map<String, dynamic> json) =>
      PlatformClubAuthor(
        id: platformInt(json['author_id']),
        userCode: platformInt(json['ucode'] ?? json['user_code']),
        nickname: platformStr(json['nickname']).trim().isEmpty
            ? '书友'
            : platformStr(json['nickname']),
        avatar: platformStr(json['avatar'] ?? json['headpic']),
      );

  final int id;

  /// Public member code used by the profile API, not the internal member ID.
  final int userCode;
  final String nickname;
  final String avatar;
}

/// Public image attached to a community topic.
class PlatformClubImage {
  const PlatformClubImage({this.position = 0, this.path = '', this.url = ''});

  factory PlatformClubImage.fromJson(Map<String, dynamic> json) {
    final path = platformStr(json['path']);
    final rawUrl = platformStr(json['url']).trim();
    return PlatformClubImage(
      position: platformInt(json['position']),
      path: path,
      url: PlatformConfig.resolveMediaUrl(rawUrl.isEmpty ? path : rawUrl),
    );
  }

  final int position;
  final String path;
  final String url;
}

/// 书友圈主题。
class PlatformClubTopic {
  PlatformClubTopic({
    this.id = 0,
    this.authorId = 0,
    this.type = 'discussion',
    this.title = '',
    this.body = '',
    this.createdAt = '',
    this.updatedAt = '',
    this.author = const PlatformClubAuthor(),
    this.books = const [],
    this.images = const [],
    this.isPinned = false,
    this.isFeatured = false,
    this.isPinnedSummary = false,
    this.likeCount = 0,
    this.liked = false,
    this.canDelete = false,
    this.version = 0,
  });

  factory PlatformClubTopic.fromJson(Map<String, dynamic> json) {
    final author = PlatformClubAuthor.fromJson(json);
    return PlatformClubTopic(
      id: platformInt(json['id']),
      authorId: platformInt(json['author_id']),
      type: platformStr(json['type']).isEmpty
          ? 'discussion'
          : platformStr(json['type']),
      title: platformStr(json['title']),
      body: platformStr(json['body']),
      createdAt: platformStr(json['created_at']),
      updatedAt: platformStr(json['updated_at']),
      author: author,
      books: [
        for (final item in platformMapList(json['books']))
          PlatformClubBook.fromJson(item),
      ],
      images: [
        for (final item in platformMapList(json['images']))
          PlatformClubImage.fromJson(item),
      ],
      isPinned: platformBool(json['is_pinned']),
      isFeatured: platformBool(json['is_featured']),
      likeCount: platformInt(json['like_count'] ?? json['likes']),
      liked: platformBool(json['liked']),
      canDelete: json['can_delete'] == true,
      version: platformInt(json['version']),
    );
  }

  final int id;
  final int authorId;
  final String type;
  final String title;
  final String body;
  final String createdAt;
  final String updatedAt;
  final PlatformClubAuthor author;
  final List<PlatformClubBook> books;
  final List<PlatformClubImage> images;
  final bool isPinned;
  final bool isFeatured;

  /// WAP pinned-list rows omit author/body, so render them as compact links.
  final bool isPinnedSummary;
  final int likeCount;
  final bool liked;

  /// The server discloses the optimistic write version only to the owner.
  final bool canDelete;
  final int version;

  PlatformClubTopic withLike(PlatformClubLikeState state) => PlatformClubTopic(
    id: id,
    authorId: authorId,
    type: type,
    title: title,
    body: body,
    createdAt: createdAt,
    updatedAt: updatedAt,
    author: author,
    books: books,
    images: images,
    isPinned: isPinned,
    isFeatured: isFeatured,
    isPinnedSummary: isPinnedSummary,
    likeCount: state.count,
    liked: state.liked,
    canDelete: canDelete,
    version: version,
  );

  String get typeLabel => type == 'recommendation' ? '荐书' : '讨论';
}

/// 书友圈回复或转发回复。
class PlatformClubReply {
  PlatformClubReply({
    this.id = 0,
    this.topicId = 0,
    this.repostId = 0,
    this.body = '',
    this.createdAt = '',
    this.author = const PlatformClubAuthor(),
    this.likeCount = 0,
    this.liked = false,
  });

  factory PlatformClubReply.fromJson(Map<String, dynamic> json) =>
      PlatformClubReply(
        id: platformInt(json['id']),
        topicId: platformInt(json['topic_id']),
        repostId: platformInt(json['repost_id']),
        body: platformStr(json['body']),
        createdAt: platformStr(json['created_at']),
        author: PlatformClubAuthor.fromJson(json),
        likeCount: platformInt(json['like_count'] ?? json['likes']),
        liked: platformBool(json['liked']),
      );

  final int id;
  final int topicId;
  final int repostId;
  final String body;
  final String createdAt;
  final PlatformClubAuthor author;
  final int likeCount;
  final bool liked;
}

class PlatformClubFeedPage {
  PlatformClubFeedPage({this.type = '', this.items = const [], this.next});

  factory PlatformClubFeedPage.fromJson(Map<String, dynamic> json) =>
      PlatformClubFeedPage(
        type: platformStr(json['type']),
        items: [
          for (final item in platformMapList(json['items']))
            PlatformClubTopic.fromJson(item),
        ],
        next: _nullableString(json['next']),
      );

  final String type;
  final List<PlatformClubTopic> items;
  final String? next;
}

class PlatformClubTopicPage {
  PlatformClubTopicPage({
    required this.topic,
    this.replies = const [],
    this.reposts = const [],
    this.nextReply,
    this.nextRepost,
  });

  factory PlatformClubTopicPage.fromJson(Map<String, dynamic> json) =>
      PlatformClubTopicPage(
        topic: PlatformClubTopic.fromJson(platformMap(json['topic'])),
        replies: [
          for (final item in platformMapList(json['replies']))
            PlatformClubReply.fromJson(item),
        ],
        reposts: [
          for (final item in platformMapList(json['reposts']))
            PlatformClubReply.fromJson(item),
        ],
        nextReply: _nullableInt(json['next_reply']),
        nextRepost: _nullableInt(json['next_repost']),
      );

  final PlatformClubTopic topic;
  final List<PlatformClubReply> replies;
  final List<PlatformClubReply> reposts;
  final int? nextReply;
  final int? nextRepost;
}

String? _nullableString(Object? value) {
  final text = platformStr(value).trim();
  return text.isEmpty ? null : text;
}

int? _nullableInt(Object? value) {
  if (value == null || value == '') return null;
  final number = platformInt(value);
  return number > 0 ? number : null;
}

String _clubCoverUrl(Map<String, dynamic> json) {
  for (final key in const [
    'cover',
    'cover_url',
    'coverUrl',
    'ico',
    'ico_url',
  ]) {
    final value = platformStr(json[key]).trim();
    if (value.isEmpty) continue;
    final url = PlatformConfig.resolveMediaUrl(value);
    if (url.isNotEmpty) return url;
  }
  return '';
}
