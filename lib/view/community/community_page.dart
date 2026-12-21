import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const _clubRed = Color(0xFFCF2938);
const _clubRedDark = Color(0xFFA91F2D);
const _clubRedWash = Color(0xFFFFF0F1);
const _clubGreen = Color(0xFF287055);
const _clubCanvas = Color(0xFFF5F5F6);
const _clubLine = Color(0xFFECECEF);

/// Native 书友圈首页，对齐 WAP 书友圈的「广场 / 荐书 / 讨论」信息流。
class CommunityPage extends StatefulWidget {
  const CommunityPage({this.api, this.active = true, super.key});

  final PlatformApi? api;
  final bool active;

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  final _scrollController = ScrollController();
  String? _type;
  String? _next;
  List<PlatformClubTopic> _topics = const [];
  String? _error;
  bool _loading = true;
  bool _loadingMore = false;
  int _requestGeneration = 0;
  bool _started = false;

  PlatformApi get _api => widget.api ?? PlatformApi.instance;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.active) _load(type: _type);
  }

  @override
  void didUpdateWidget(covariant CommunityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && !_started) {
      _load(type: _type);
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 420) _loadMore();
  }

  Future<void> _load({required String? type}) async {
    if (!mounted) return;
    _started = true;
    final generation = ++_requestGeneration;
    setState(() {
      _type = type;
      _next = null;
      _topics = const [];
      _error = null;
      _loading = true;
      _loadingMore = false;
    });
    try {
      final page = await _api.clubFeed(type: _type);
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _topics = page.items;
        _next = page.next;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _error = _errorMessage(error, fallback: '书友圈加载失败');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final cursor = _next;
    if (_loading || _loadingMore || cursor == null) return;
    final generation = _requestGeneration;
    setState(() => _loadingMore = true);
    try {
      final page = await _api.clubFeed(type: _type, cursor: cursor);
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _topics = [..._topics, ...page.items];
        _next = page.next;
        _error = null;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _loadingMore = false;
        _error = _errorMessage(error, fallback: '加载更多失败');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _clubCanvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _CommunityHeader(onSearch: _showSearchUnavailable),
            _CategoryBar(
              selected: _type,
              onSelected: (type) => _load(type: type),
            ),
            Expanded(
              child: RefreshIndicator(
                color: _clubRed,
                backgroundColor: Colors.white,
                onRefresh: () => _load(type: _type),
                child: _buildFeed(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSearchUnavailable() {
    BotToast.showText(text: '书友圈搜索功能暂未开放');
  }

  Widget _buildFeed() {
    const physics = AlwaysScrollableScrollPhysics(
      parent: BouncingScrollPhysics(),
    );
    if (_loading && _topics.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: physics,
        children: const [
          SizedBox(height: 120),
          Center(child: CircularProgressIndicator(color: _clubRed)),
        ],
      );
    }
    if (_error != null && _topics.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: physics,
        children: [
          const SizedBox(height: 90),
          _ErrorState(
            message: _error!,
            onRetry: () => _load(type: _type),
          ),
        ],
      );
    }
    return ListView.builder(
      controller: _scrollController,
      physics: physics,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 22),
      itemCount: _topics.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return const _FeedHeading();
        }
        if (index <= _topics.length) {
          final topic = _topics[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TopicCard(
              topic: topic,
              onOpen: () => _openTopic(topic.id),
              onBook: (book) => _openBook(book.id),
            ),
          );
        }
        if (_loadingMore) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: CircularProgressIndicator(color: _clubRed)),
          );
        }
        if (_error != null) {
          return _ErrorState(message: _error!, onRetry: _loadMore);
        }
        return const SizedBox(height: 12);
      },
    );
  }

  Future<void> _openTopic(int id) async {
    if (id <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommunityTopicPage(topicId: id, api: _api),
      ),
    );
  }

  Future<void> _openBook(int id) async {
    if (id <= 0) return;
    await openPlatformBookDetail(context, id, api: _api);
  }
}

class CommunityTopicPage extends StatefulWidget {
  const CommunityTopicPage({required this.topicId, this.api, super.key});

  final int topicId;
  final PlatformApi? api;

  @override
  State<CommunityTopicPage> createState() => _CommunityTopicPageState();
}

class _CommunityTopicPageState extends State<CommunityTopicPage> {
  PlatformClubTopicPage? _page;
  String? _error;

  PlatformApi get _api => widget.api ?? PlatformApi.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
    });
    try {
      final page = await _api.clubTopic(widget.topicId);
      if (!mounted) return;
      setState(() => _page = page);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _errorMessage(error, fallback: '主题加载失败'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _clubCanvas,
      appBar: AppBar(
        title: const Text('主题详情'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      body: _page == null
          ? (_error == null
                ? const Center(
                    child: CircularProgressIndicator(color: _clubRed),
                  )
                : _ErrorState(message: _error!, onRetry: _load))
          : _buildDetail(_page!),
    );
  }

  Widget _buildDetail(PlatformClubTopicPage page) {
    return RefreshIndicator(
      color: _clubRed,
      backgroundColor: Colors.white,
      onRefresh: _load,
      child: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
        children: [
          _TopicCard(
            topic: page.topic,
            expanded: true,
            onOpen: null,
            onBook: (book) =>
                openPlatformBookDetail(context, book.id, api: _api),
          ),
          const SizedBox(height: 18),
          _SectionTitle(title: '讨论', count: page.replies.length),
          if (page.replies.isEmpty)
            const _EmptyPanel(text: '还没有回复，来做第一个交流的人吧')
          else
            _ReplyPanel(replies: page.replies),
          if (page.reposts.isNotEmpty) ...[
            const SizedBox(height: 18),
            _SectionTitle(title: '转发', count: page.reposts.length),
            _ReplyPanel(replies: page.reposts, repost: true),
          ],
          if (page.nextReply != null || page.nextRepost != null)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Text(
                '更多回复请前往网页书友圈查看',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF73747A), fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _CommunityHeader extends StatelessWidget {
  const _CommunityHeader({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => Container(
    height: 60,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: _clubLine)),
    ),
    child: Row(
      children: [
        const Text(
          '关注',
          style: TextStyle(color: Color(0xFFA7A8AC), fontSize: 16),
        ),
        const SizedBox(width: 28),
        const Text(
          '广场',
          style: TextStyle(
            color: Color(0xFF242427),
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        IconButton(
          onPressed: onSearch,
          tooltip: '搜索',
          icon: const Icon(
            CupertinoIcons.search,
            size: 21,
            color: Color(0xFF242427),
          ),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        ),
      ],
    ),
  );
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({required this.selected, required this.onSelected});

  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    height: 58,
    color: Colors.white,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      children: [
        _pill('推荐', null),
        _pill('荐书', 'recommendation'),
        _pill('讨论', 'discussion'),
        const Padding(
          padding: EdgeInsets.only(left: 10, top: 7),
          child: Text(
            '专栏 · 书单暂未开放',
            style: TextStyle(color: Color(0xFFB4B5BA), fontSize: 12),
          ),
        ),
      ],
    ),
  );

  Widget _pill(String label, String? value) {
    final active = selected == value;
    return Padding(
      padding: const EdgeInsets.only(right: 9),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onSelected(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 17),
          decoration: BoxDecoration(
            color: active ? _clubRedWash : const Color(0xFFEDEDF0),
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: active ? _clubRed : const Color(0xFF73747A),
              fontSize: 14,
              fontWeight: active ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedHeading extends StatelessWidget {
  const _FeedHeading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(2, 16, 2, 11),
    child: Text(
      '最新动态',
      style: TextStyle(
        color: Color(0xFF242427),
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _TopicCard extends StatelessWidget {
  const _TopicCard({
    required this.topic,
    required this.onOpen,
    required this.onBook,
    this.expanded = false,
  });

  final PlatformClubTopic topic;
  final VoidCallback? onOpen;
  final ValueChanged<PlatformClubBook> onBook;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final body = topic.body.trim();
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(expanded ? 12 : 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AuthorLine(author: topic.author, createdAt: topic.createdAt),
              const SizedBox(height: 11),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TypeTag(type: topic.type),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      topic.title,
                      maxLines: expanded ? null : 2,
                      overflow: expanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF242427),
                        fontSize: 16,
                        height: 1.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (body.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
                  body,
                  maxLines: expanded ? null : 5,
                  overflow: expanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF34353A),
                    fontSize: 15,
                    height: 1.75,
                  ),
                ),
              ],
              if (topic.books.isNotEmpty) ...[
                const SizedBox(height: 13),
                _BookGrid(books: topic.books, onBook: onBook),
              ],
              const SizedBox(height: 8),
              const Divider(height: 1, color: _clubLine),
              _TopicActions(topic: topic, onOpen: onOpen),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthorLine extends StatelessWidget {
  const _AuthorLine({required this.author, required this.createdAt});

  final PlatformClubAuthor author;
  final String createdAt;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _ClubAvatar(author: author),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              author.nickname,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF242427),
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _formatClubDate(createdAt),
              style: const TextStyle(color: Color(0xFF73747A), fontSize: 11),
            ),
          ],
        ),
      ),
      const Icon(CupertinoIcons.ellipsis, color: Color(0xFF73747A), size: 19),
    ],
  );
}

class _ClubAvatar extends StatelessWidget {
  const _ClubAvatar({required this.author});

  final PlatformClubAuthor author;

  @override
  Widget build(BuildContext context) {
    final url = PicWidget.normalizeUrl(
      author.avatar,
      baseUrl: PlatformConfig.webBase,
    );
    return ClipOval(
      child: SizedBox(
        width: 40,
        height: 40,
        child: url.isEmpty
            ? const ColoredBox(
                color: Color(0xFFFFE8E8),
                child: Center(
                  child: Text(
                    '书',
                    style: TextStyle(
                      color: _clubRed,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: Color(0xFFFFE8E8),
                  child: Center(
                    child: Text(
                      '书',
                      style: TextStyle(
                        color: _clubRed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _TypeTag extends StatelessWidget {
  const _TypeTag({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final recommendation = type == 'recommendation';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: recommendation ? _clubRedWash : const Color(0xFFEDF8F2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Text(
          recommendation ? '荐书' : '讨论',
          style: TextStyle(
            color: recommendation ? _clubRed : _clubGreen,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({required this.books, required this.onBook});

  final List<PlatformClubBook> books;
  final ValueChanged<PlatformClubBook> onBook;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final book in books)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _BookCard(book: book, onTap: () => onBook(book)),
        ),
    ],
  );
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.book, required this.onTap});

  final PlatformClubBook book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = book.available && book.id > 0;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        constraints: const BoxConstraints(minHeight: 106),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F8),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            PicWidget(
              book.cover,
              width: 55,
              height: 76,
              radius: 4,
              baseUrl: PlatformConfig.webBase,
              placeholder: const ColoredBox(
                color: Color(0xFFEDEEF1),
                child: Center(
                  child: Icon(
                    CupertinoIcons.book,
                    color: Color(0xFF9A9DA5),
                    size: 21,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    book.title.isEmpty ? '未命名作品' : book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF242427),
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    book.author.isEmpty ? '未知作者' : book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF73747A),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              enabled ? '阅读' : '不可用',
              style: TextStyle(
                color: enabled ? _clubRed : const Color(0xFF73747A),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopicActions extends StatelessWidget {
  const _TopicActions({required this.topic, required this.onOpen});

  final PlatformClubTopic topic;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _ActionButton(
          icon: CupertinoIcons.arrow_2_squarepath,
          label: '转发',
          onTap: _closed,
        ),
      ),
      Expanded(
        child: _ActionButton(
          icon: CupertinoIcons.chat_bubble,
          label: '评论',
          onTap: onOpen ?? _closed,
        ),
      ),
      Expanded(
        child: _ActionButton(
          icon: topic.liked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
          label: topic.likeCount > 0 ? '赞 ${topic.likeCount}' : '赞',
          color: topic.liked ? _clubRed : const Color(0xFF595960),
          onTap: _closed,
        ),
      ),
    ],
  );

  void _closed() => BotToast.showText(text: '互动功能暂未开放，请前往网页书友圈');
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 17),
    label: Text(label, overflow: TextOverflow.ellipsis),
    style: TextButton.styleFrom(
      foregroundColor: color ?? const Color(0xFF595960),
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 11, left: 2),
    child: Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 7),
        Text(
          '$count',
          style: const TextStyle(color: Color(0xFF73747A), fontSize: 12),
        ),
      ],
    ),
  );
}

class _ReplyPanel extends StatelessWidget {
  const _ReplyPanel({required this.replies, this.repost = false});

  final List<PlatformClubReply> replies;
  final bool repost;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var index = 0; index < replies.length; index++) ...[
          if (index > 0) const Divider(height: 1, color: _clubLine),
          _ReplyTile(reply: replies[index], repost: repost),
        ],
      ],
    ),
  );
}

class _ReplyTile extends StatelessWidget {
  const _ReplyTile({required this.reply, required this.repost});

  final PlatformClubReply reply;
  final bool repost;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AuthorLine(author: reply.author, createdAt: reply.createdAt),
        const SizedBox(height: 8),
        Text(
          reply.body,
          style: const TextStyle(
            color: Color(0xFF3E3E42),
            fontSize: 15,
            height: 1.7,
          ),
        ),
        if (reply.likeCount > 0)
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '赞 ${reply.likeCount}',
              style: TextStyle(
                color: reply.liked ? _clubRed : const Color(0xFF73747A),
                fontSize: 12,
              ),
            ),
          ),
        if (repost)
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Text(
              '转发回复',
              style: TextStyle(color: _clubRedDark, fontSize: 11),
            ),
          ),
      ],
    ),
  );
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Color(0xFF73747A)),
    ),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF73747A)),
        ),
        const SizedBox(height: 10),
        TextButton(onPressed: onRetry, child: const Text('重试')),
      ],
    ),
  );
}

String _formatClubDate(String raw) {
  final date = DateTime.tryParse(raw.replaceFirst(' ', 'T'))?.toLocal();
  if (date == null) return raw.isEmpty ? '刚刚' : raw;
  final now = DateTime.now();
  if (date.year == now.year && date.month == now.month && date.day == now.day) {
    return DateFormat('HH:mm').format(date);
  }
  return DateFormat('MM-dd HH:mm').format(date);
}

String _errorMessage(Object error, {required String fallback}) =>
    error is PlatformApiException && error.message.isNotEmpty
    ? error.message
    : fallback;
