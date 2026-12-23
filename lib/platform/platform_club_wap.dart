import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_config.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// Parser for the public WAP community page.
///
/// The App API was added after the WAP community shipped. Keeping this parser
/// lets older deployments continue to render the public read-only feed until
/// `/api/v1/index.php?r=club/*` is deployed.
class PlatformClubWapParser {
  PlatformClubWapParser({Uri? baseUri})
    : baseUri = baseUri ?? Uri.parse('${PlatformConfig.webBase}/');

  final Uri baseUri;

  PlatformClubFeedPage parseFeed(String source) {
    final document = html_parser.parse(source);
    final cards = document.querySelectorAll(
      '.club-topic-list .club-topic-card',
    );
    return PlatformClubFeedPage(
      type: _typeFromDocument(document),
      items: [
        ..._pinnedTopics(document),
        for (final card in cards) _topic(card),
      ],
      next: _nextFeedCursor(document),
    );
  }

  PlatformClubTopicPage parseTopic(String source, {required int topicId}) {
    final document = html_parser.parse(source);
    final card = document.querySelector('.club-thread.club-topic-card');
    final topic = card == null
        ? PlatformClubTopic(id: topicId)
        : _topic(card, fallbackId: topicId);
    final replies = _replies(document.querySelector('.club-discussion'));
    final reposts = _replies(document.querySelector('.club-reposts'));
    return PlatformClubTopicPage(
      topic: topic,
      replies: replies,
      reposts: reposts,
      nextReply: _nextReplyCursor(document.querySelector('.club-discussion')),
      nextRepost: _nextReplyCursor(document.querySelector('.club-reposts')),
    );
  }

  PlatformClubTopic _topic(Element card, {int fallbackId = 0}) {
    final title = _text(card.querySelector('h1, h3'));
    final body = _text(card.querySelector('.club-topic-body, .club-feed-body'));
    final tag = _text(card.querySelector('.club-tag'));
    final id = _topicId(card) ?? fallbackId;
    return PlatformClubTopic(
      id: id,
      author: _author(card),
      type: tag == '荐书' || tag == '推书' ? 'recommendation' : 'discussion',
      title: title,
      body: body,
      createdAt: _createdAt(card),
      updatedAt: _createdAt(card),
      books: _books(card),
      images: _images(card),
      isPinned: card.querySelector('.club-pinned-label') != null,
      isFeatured: card.querySelector('.club-featured-label') != null,
      likeCount: _likeCount(card),
      liked: false,
    );
  }

  PlatformClubAuthor _author(Element root) {
    final name = _text(root.querySelector('.club-byline-name'));
    final avatar = _absoluteUrl(
      root.querySelector('.club-avatar img')?.attributes['src'],
    );
    final profileHref = root
        .querySelector('a[href*="profile/user/"]')
        ?.attributes['href'];
    return PlatformClubAuthor(
      userCode: _userCode(profileHref),
      nickname: _looksLikeCloudflarePlaceholder(name) ? '书友' : name,
      avatar: avatar,
    );
  }

  List<PlatformClubTopic> _pinnedTopics(Document document) {
    return [
      for (final row in document.querySelectorAll(
        '.club-pinned-list .club-pinned-row',
      ))
        if (_topicId(row) case final id?)
          PlatformClubTopic(
            id: id,
            title: _text(row.querySelector('.club-pinned-title')),
            type: _typeFromDocument(document) == 'recommendation'
                ? 'recommendation'
                : 'discussion',
            isPinned: true,
            isFeatured: row.querySelector('.club-featured-label') != null,
            isPinnedSummary: true,
          ),
    ];
  }

  List<PlatformClubImage> _images(Element root) {
    final nodes = root.querySelectorAll(
      '.club-feed-images img, .club-topic-images img',
    );
    return [
      for (var i = 0; i < nodes.length; i++)
        PlatformClubImage(
          position: i + 1,
          path: nodes[i].attributes['src'] ?? '',
          url: _absoluteUrl(
            nodes[i].attributes['src'] ?? nodes[i].parent?.attributes['href'],
          ),
        ),
    ];
  }

  List<PlatformClubBook> _books(Element root) {
    return [
      for (final card in root.querySelectorAll('.club-book-card'))
        PlatformClubBook(
          id: _bookId(card.attributes['href']),
          title: _text(card.querySelector('.club-book-label strong')),
          author: _bookAuthor(card),
          cover: _absoluteUrl(
            card.querySelector('.club-cover img')?.attributes['src'],
          ),
        ),
    ];
  }

  List<PlatformClubReply> _replies(Element? section) {
    if (section == null) return const [];
    return [
      for (final item in section.querySelectorAll('.club-reply'))
        PlatformClubReply(
          id: _replyId(item),
          topicId: 0,
          repostId: _replyId(item),
          body: _text(item.querySelector('.club-prose')),
          createdAt: _createdAt(item),
          author: _author(item),
          likeCount: _likeCount(item),
          liked: false,
        ),
    ];
  }

  String _typeFromDocument(Document document) {
    final active = document.querySelector('.club-category-pill.is-active');
    final text = _text(active);
    if (text == '荐书') return 'recommendation';
    if (text == '讨论') return 'discussion';
    return '';
  }

  String? _nextFeedCursor(Document document) {
    final href = document
        .querySelector('.club-page-nav a[rel="next"]')
        ?.attributes['href'];
    if (href == null || href.isEmpty) return null;
    return _resolve(href).queryParameters['cursor'];
  }

  int? _nextReplyCursor(Element? section) {
    final href = section?.querySelector('a[rel="next"]')?.attributes['href'];
    if (href == null || href.isEmpty) return null;
    final query = _resolve(href).queryParameters;
    return int.tryParse(query['after'] ?? query['reply'] ?? '');
  }

  int? _topicId(Element root) {
    final links = [
      if (root.localName == 'a' && root.attributes.containsKey('href')) root,
      ...root.querySelectorAll('a[href]'),
    ];
    for (final link in links) {
      final match = RegExp(
        r'/club/t/([1-9][0-9]*)',
      ).firstMatch(link.attributes['href'] ?? '');
      final id = int.tryParse(match?.group(1) ?? '');
      if (id != null) return id;
    }
    return null;
  }

  int _replyId(Element root) {
    final raw = root.attributes['id'] ?? '';
    final fromId = RegExp(r'(?:reply-|repost-)([1-9][0-9]*)').firstMatch(raw);
    if (fromId != null) return int.parse(fromId.group(1)!);
    for (final link in root.querySelectorAll('a[href]')) {
      final href = link.attributes['href'] ?? '';
      final match = RegExp(
        r'(?:reply=|reposts/)([1-9][0-9]*)',
      ).firstMatch(href);
      final id = int.tryParse(match?.group(1) ?? '');
      if (id != null) return id;
    }
    return 0;
  }

  int _userCode(String? href) {
    final match = RegExp(
      r'/profile/user/([1-9][0-9]*)/?',
    ).firstMatch(href ?? '');
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  int _bookId(String? href) {
    final match = RegExp(
      r'/contents/[0-9]+/([0-9]+)\.html',
    ).firstMatch(href ?? '');
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  String _bookAuthor(Element card) {
    final text = _text(card.querySelector('.club-book-label small'));
    return text.replaceFirst(RegExp(r'\s*[·•]\s*站内作品\s*$'), '').trim();
  }

  String _createdAt(Element root) {
    final time = root.querySelector('time');
    return time?.attributes['datetime'] ?? _text(time);
  }

  int _likeCount(Element root) {
    final text = _text(root.querySelector('.club-like-count'));
    final match = RegExp(r'[0-9]+').firstMatch(text);
    return int.tryParse(match?.group(0) ?? '') ?? 0;
  }

  Uri _resolve(String value) => baseUri.resolve(value);

  String _absoluteUrl(String? value) {
    if (value == null || value.trim().isEmpty) return '';
    return _resolve(value.trim()).toString();
  }

  static String _text(Element? element) => element?.text.trim() ?? '';

  static bool _looksLikeCloudflarePlaceholder(String value) {
    return value.isEmpty ||
        value.contains('email') ||
        value.startsWith('[') ||
        value == '[email protected]';
  }
}
