import 'dart:async';

import 'package:book/common/pic_widget.dart';
import 'package:book/event/event.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/platform/platform_request_id.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/community/community_composer_page.dart';
import 'package:book/view/community/community_interactions.dart';
import 'package:book/view/community/community_topic_menu.dart';
import 'package:book/view/person/public_user_profile_page.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const _clubRed = Color(0xFFCF2938);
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
  late final StreamSubscription<ClubTopicDeleted> _deletions;
  final _removedTopics = <int>{};
  String? _type;
  String? _next;
  List<PlatformClubTopic> _topics = const [];
  String? _error;
  bool _loading = true;
  bool _loadingMore = false;
  int _requestGeneration = 0;
  bool _started = false;
  bool _openingComposer = false;
  final _likes = <int, PlatformClubLikeState>{};
  final _liking = <int>{};

  PlatformApi get _api => widget.api ?? PlatformApi.instance;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    PlatformSession.changes.addListener(_onAccountChanged);
    PlatformSession.profileChanges.addListener(_onOwnProfileChanged);
    _deletions = eventBus.on<ClubTopicDeleted>().listen(_onTopicDeleted);
    if (widget.active) _load(type: _type);
  }

  @override
  void didUpdateWidget(covariant CommunityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && (!_started || oldWidget.api != widget.api)) {
      _load(type: _type);
    }
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_onAccountChanged);
    PlatformSession.profileChanges.removeListener(_onOwnProfileChanged);
    unawaited(_deletions.cancel());
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 420) _loadMore();
  }

  void _onAccountChanged() {
    if (widget.active) {
      unawaited(_load(type: _type));
    } else {
      _requestGeneration++;
      _started = false;
      _likes.clear();
    }
  }

  void _onOwnProfileChanged() {
    final profile = PlatformSession.profileChanges.value;
    if (profile == null || PlatformSession.account?.id != profile.ucode) return;
    if (widget.active) {
      unawaited(_load(type: _type));
    } else {
      // Reload on activation; the server remains the source of truth for all posts.
      _requestGeneration++;
      _started = false;
    }
  }

  void _onTopicDeleted(ClubTopicDeleted event) {
    if (!_removedTopics.add(event.topicId)) return;
    if (!_topics.any((topic) => topic.id == event.topicId)) return;
    setState(() {
      _topics = _topics.where((topic) => topic.id != event.topicId).toList();
      _likes.remove(event.topicId);
    });
    if (_topics.isEmpty && widget.active) unawaited(_loadMore());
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
      _likes.clear();
    });
    try {
      final page = await _api.clubFeed(type: _type);
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _topics = page.items
            .where((topic) => !_removedTopics.contains(topic.id))
            .toList();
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
      final existing = _topics.map((topic) => topic.id).toSet();
      setState(() {
        _topics = [
          ..._topics,
          ...page.items.where(
            (topic) =>
                !_removedTopics.contains(topic.id) && existing.add(topic.id),
          ),
        ];
        _next = page.next == cursor ? null : page.next;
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openComposer,
        backgroundColor: _clubRed,
        foregroundColor: Colors.white,
        icon: const Icon(CupertinoIcons.pencil),
        label: const Text('发帖'),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _CommunityHeader(),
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

  Future<void> _openComposer() async {
    if (_openingComposer) return;
    _openingComposer = true;
    try {
      final account = await ensureClubAccount(context);
      if (account == null || !mounted) return;
      final topic = await Navigator.of(context).push<PlatformClubTopic>(
        MaterialPageRoute(
          builder: (_) => CommunityComposerPage(
            api: _api,
            account: account,
            initialType: _type,
          ),
        ),
      );
      if (topic == null || !mounted) return;
      unawaited(_load(type: _type));
      await _openTopic(topic.id);
    } finally {
      _openingComposer = false;
    }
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
    final pinned = _topics
        .where((topic) => topic.isPinned || topic.isPinnedSummary)
        .toList();
    final regular = _topics
        .where((topic) => !topic.isPinned && !topic.isPinnedSummary)
        .toList();
    return ListView.builder(
      controller: _scrollController,
      physics: physics,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
      itemCount: pinned.length + regular.length + 2,
      itemBuilder: (context, index) {
        if (index < pinned.length) {
          final topic = pinned[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: _PinnedTopicRow(
              topic: topic,
              onTap: () => _openTopic(topic.id),
              menu: _topicMenu(topic),
            ),
          );
        }
        if (index == pinned.length) {
          return const _FeedHeading();
        }
        final regularIndex = index - pinned.length - 1;
        if (regularIndex < regular.length) {
          final topic = regular[regularIndex];
          final like =
              _likes[topic.id] ??
              PlatformClubLikeState(liked: topic.liked, count: topic.likeCount);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TopicCard(
              api: _api,
              topic: topic.withLike(like),
              menu: _topicMenu(topic),
              onOpen: () => _openTopic(topic.id),
              onComment: () => _openTopic(topic.id),
              onRepost: () => _repost(topic.id),
              onLike: _liking.contains(topic.id)
                  ? null
                  : () => _like(topic.id, like),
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
        if (_topics.isEmpty) return const _EmptyPanel(text: '这里还没有帖子');
        return const SizedBox(height: 12);
      },
    );
  }

  Widget _topicMenu(PlatformClubTopic topic) => ClubTopicMenuButton(
    key: ValueKey('club-feed-topic-menu-${topic.id}'),
    api: _api,
    topic: topic,
    onStale: () => _load(type: _type),
  );

  Future<void> _openTopic(int id) async {
    if (id <= 0 || _removedTopics.contains(id)) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommunityTopicPage(
          topicId: id,
          api: _api,
          onTopicLike: (state) {
            if (mounted && !_removedTopics.contains(id)) {
              setState(() => _likes[id] = state);
            }
          },
        ),
      ),
    );
  }

  Future<void> _openBook(int id) async {
    if (id <= 0) return;
    await openPlatformBookDetail(context, id, api: _api);
  }

  Future<void> _repost(int topicId) async {
    final reply = await composeClubResponse(
      context,
      api: _api,
      topicId: topicId,
      repost: true,
    );
    if (!mounted || reply == null) return;
    _showClubMessage(context, '已转发');
  }

  Future<void> _like(int topicId, PlatformClubLikeState previous) async {
    if (!_liking.add(topicId)) return;
    setState(() {});
    try {
      final account = await ensureClubAccount(context);
      if (!mounted || account == null) return;
      final revision = PlatformSession.revision;
      final state = await _api.setClubLike(
        account,
        targetType: 'topic',
        targetId: topicId,
        liked: !previous.liked,
        requestKey: newPlatformRequestId(),
      );
      if (mounted &&
          revision == PlatformSession.revision &&
          !_removedTopics.contains(topicId)) {
        setState(() => _likes[topicId] = state);
      }
    } on PlatformApiException catch (error) {
      if (mounted) _showClubMessage(context, error.toString());
    } finally {
      _liking.remove(topicId);
      if (mounted) setState(() {});
    }
  }
}

class CommunityTopicPage extends StatefulWidget {
  const CommunityTopicPage({
    required this.topicId,
    this.api,
    this.onTopicLike,
    super.key,
  });

  final int topicId;
  final PlatformApi? api;
  final ValueChanged<PlatformClubLikeState>? onTopicLike;

  @override
  State<CommunityTopicPage> createState() => _CommunityTopicPageState();
}

class _CommunityTopicPageState extends State<CommunityTopicPage> {
  late final StreamSubscription<ClubTopicDeleted> _deletions;
  PlatformClubTopicPage? _page;
  String? _error;
  int _generation = 0;
  bool _loading = false;
  bool _paging = false;
  bool _composing = false;
  bool _deleted = false;
  final _likes = <(String, int), PlatformClubLikeState>{};
  final _liking = <(String, int)>{};

  PlatformApi get _api => widget.api ?? PlatformApi.instance;

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_onAccountChanged);
    PlatformSession.profileChanges.addListener(_onOwnProfileChanged);
    _deletions = eventBus.on<ClubTopicDeleted>().listen(_onTopicDeleted);
    _load();
  }

  @override
  void didUpdateWidget(covariant CommunityTopicPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topicId != widget.topicId) _deleted = false;
    if (oldWidget.topicId != widget.topicId || oldWidget.api != widget.api) {
      _onAccountChanged();
    }
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_onAccountChanged);
    PlatformSession.profileChanges.removeListener(_onOwnProfileChanged);
    unawaited(_deletions.cancel());
    super.dispose();
  }

  void _onAccountChanged() {
    _page = null;
    unawaited(_load());
  }

  void _onOwnProfileChanged() {
    final profile = PlatformSession.profileChanges.value;
    if (profile == null || PlatformSession.account?.id != profile.ucode) return;
    _page = null;
    unawaited(_load());
  }

  void _onTopicDeleted(ClubTopicDeleted event) {
    if (event.topicId != widget.topicId || _deleted) return;
    _generation++;
    setState(() {
      _deleted = true;
      _page = null;
    });
    if (ModalRoute.isCurrentOf(context) == true) {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  Future<void> _load() async {
    if (_deleted) return;
    final generation = ++_generation;
    setState(() {
      _error = null;
      _loading = true;
      _paging = false;
      _likes.clear();
    });
    try {
      final page = await _api.clubTopic(widget.topicId);
      if (!mounted || generation != _generation) return;
      setState(() => _page = page);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        if (error is PlatformApiException &&
            (error.code == 403 || error.code == 404)) {
          _page = null;
        }
        _error = _errorMessage(error, fallback: '主题加载失败');
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore({required bool repost}) async {
    final page = _page;
    final next = repost ? page?.nextRepost : page?.nextReply;
    if (next == null || _loading || _paging) return;
    final generation = _generation;
    setState(() => _paging = true);
    try {
      final result = await _api.clubTopic(
        widget.topicId,
        after: repost ? null : next,
        repostAfter: repost ? next : null,
      );
      if (!mounted || generation != _generation) return;
      final current = _page!;
      setState(() {
        _page = PlatformClubTopicPage(
          topic: result.topic,
          replies: repost
              ? current.replies
              : _mergeReplies(current.replies, result.replies),
          reposts: repost
              ? _mergeReplies(current.reposts, result.reposts)
              : current.reposts,
          nextReply: repost
              ? current.nextReply
              : _advancedCursor(next, result.nextReply),
          nextRepost: repost
              ? _advancedCursor(next, result.nextRepost)
              : current.nextRepost,
        );
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        _showClubMessage(context, _errorMessage(error, fallback: '加载更多失败'));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _paging = false);
    }
  }

  Future<void> _compose({required bool repost}) async {
    if (_composing) return;
    _composing = true;
    try {
      final result = await composeClubResponse(
        context,
        api: _api,
        topicId: widget.topicId,
        repost: repost,
      );
      if (!mounted ||
          _deleted ||
          result == null ||
          result.topicId != widget.topicId) {
        return;
      }
      final page = _page;
      if (page != null) {
        setState(
          () => _page = PlatformClubTopicPage(
            topic: page.topic,
            replies: repost
                ? page.replies
                : _mergeReplies(page.replies, [result]),
            reposts: repost
                ? _mergeReplies(page.reposts, [result])
                : page.reposts,
            nextReply: page.nextReply,
            nextRepost: page.nextRepost,
          ),
        );
      } else {
        await _load();
      }
      if (mounted) _showClubMessage(context, repost ? '已转发' : '回复已发布');
    } finally {
      _composing = false;
    }
  }

  Future<void> _like(String type, int id, bool wasLiked) async {
    final key = (type, id);
    if (id <= 0 || !_liking.add(key)) return;
    setState(() {});
    try {
      final account = await ensureClubAccount(context);
      if (account == null || !mounted) return;
      final revision = PlatformSession.revision;
      final state = await _api.setClubLike(
        account,
        targetType: type,
        targetId: id,
        liked: !wasLiked,
        requestKey: newPlatformRequestId(),
      );
      if (!mounted || _deleted || revision != PlatformSession.revision) return;
      setState(() => _likes[key] = state);
      if (type == 'topic' && id == widget.topicId) {
        widget.onTopicLike?.call(state);
      }
    } on PlatformApiException catch (error) {
      if (mounted) _showClubMessage(context, error.toString());
    } finally {
      _liking.remove(key);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('club/topic', _topicScreen(context));

  Widget _topicScreen(BuildContext context) {
    final page = _page;
    return Scaffold(
      backgroundColor: _clubCanvas,
      appBar: AppBar(
        title: const Text('主题详情'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (page != null)
            ClubTopicMenuButton(
              key: ValueKey('club-detail-topic-menu-${page.topic.id}'),
              api: _api,
              topic: page.topic,
              onStale: _load,
            ),
        ],
      ),
      body: _deleted
          ? const Center(child: Text('帖子已删除'))
          : page == null
          ? (_error == null
                ? const Center(
                    child: CircularProgressIndicator(color: _clubRed),
                  )
                : _ErrorState(message: _error!, onRetry: _load))
          : _buildDetail(page),
    );
  }

  Widget _buildDetail(PlatformClubTopicPage page) {
    final topic = page.topic;
    final topicKey = ('topic', topic.id);
    final topicLike = _likes[topicKey];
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
          if (_error != null) _ErrorState(message: _error!, onRetry: _load),
          _TopicCard(
            api: _api,
            topic: topicLike == null ? topic : topic.withLike(topicLike),
            expanded: true,
            onOpen: null,
            onComment: () => _compose(repost: false),
            onRepost: () => _compose(repost: true),
            onLike: _liking.contains(topicKey)
                ? null
                : () =>
                      _like('topic', topic.id, topicLike?.liked ?? topic.liked),
            onBook: (book) =>
                openPlatformBookDetail(context, book.id, api: _api),
          ),
          const SizedBox(height: 18),
          _SectionTitle(title: '讨论', count: page.replies.length),
          if (page.replies.isEmpty)
            const _EmptyPanel(text: '还没有回复，来做第一个交流的人吧')
          else
            _replyPanel(page.replies, type: 'reply'),
          if (page.nextReply != null)
            TextButton(
              onPressed: _paging ? null : () => _loadMore(repost: false),
              child: const Text('加载更多回复'),
            ),
          if (page.reposts.isNotEmpty) ...[
            const SizedBox(height: 18),
            _SectionTitle(title: '转发', count: page.reposts.length),
            _replyPanel(page.reposts, type: 'repost'),
          ],
          if (page.nextRepost != null)
            TextButton(
              onPressed: _paging ? null : () => _loadMore(repost: true),
              child: const Text('加载更多转发'),
            ),
          if (_paging)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Center(child: CircularProgressIndicator(color: _clubRed)),
            ),
        ],
      ),
    );
  }

  Widget _replyPanel(List<PlatformClubReply> replies, {required String type}) =>
      _ReplyPanel(
        api: _api,
        replies: replies,
        likeState: (reply) =>
            _likes[(type, reply.id)] ??
            PlatformClubLikeState(liked: reply.liked, count: reply.likeCount),
        canLike: (reply) => !_liking.contains((type, reply.id)),
        onLike: (reply, liked) => _like(type, reply.id, liked),
      );
}

List<PlatformClubReply> _mergeReplies(
  List<PlatformClubReply> items,
  List<PlatformClubReply> added,
) {
  final byId = {
    for (final item in items) item.id: item,
    for (final item in added) item.id: item,
  };
  return byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
}

int? _advancedCursor(int previous, int? next) =>
    next != null && next > previous ? next : null;

void _showClubMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _CommunityHeader extends StatelessWidget {
  const _CommunityHeader();

  @override
  Widget build(BuildContext context) => Container(
    height: 60,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: _clubLine)),
    ),
    alignment: Alignment.centerLeft,
    child: const Text(
      '书友圈',
      style: TextStyle(
        color: Color(0xFF242427),
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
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
    required this.api,
    required this.topic,
    required this.onOpen,
    required this.onBook,
    required this.onComment,
    required this.onRepost,
    required this.onLike,
    this.expanded = false,
    this.menu,
  });

  final PlatformApi api;
  final PlatformClubTopic topic;
  final VoidCallback? onOpen;
  final ValueChanged<PlatformClubBook> onBook;
  final VoidCallback onComment;
  final VoidCallback onRepost;
  final VoidCallback? onLike;
  final bool expanded;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final body = topic.body.trim();
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _AuthorLine(
                      api: api,
                      author: topic.author,
                      createdAt: topic.createdAt,
                    ),
                  ),
                  ?menu,
                ],
              ),
              const SizedBox(height: 11),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _TypeTag(type: topic.type),
                  if (topic.isPinned) const _ModerationTag(label: '置顶'),
                  if (topic.isFeatured) const _ModerationTag(label: '精华'),
                ],
              ),
              if (topic.title.trim().isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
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
              ],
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
              if (topic.images.isNotEmpty) ...[
                const SizedBox(height: 12),
                _ImageGrid(images: topic.images, expanded: expanded),
              ],
              if (topic.books.isNotEmpty) ...[
                const SizedBox(height: 13),
                _BookGrid(books: topic.books, onBook: onBook),
              ],
              const SizedBox(height: 8),
              const Divider(height: 1, color: _clubLine),
              _TopicActions(
                topic: topic,
                onComment: onComment,
                onRepost: onRepost,
                onLike: onLike,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinnedTopicRow extends StatelessWidget {
  const _PinnedTopicRow({
    required this.topic,
    required this.onTap,
    required this.menu,
  });

  final PlatformClubTopic topic;
  final VoidCallback onTap;
  final Widget menu;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 3),
        child: Row(
          children: [
            const _ModerationTag(label: '置顶'),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                topic.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF242427),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (topic.isFeatured) ...[
              const SizedBox(width: 7),
              const _ModerationTag(label: '精华'),
            ],
            menu,
          ],
        ),
      ),
    ),
  );
}

class _AuthorLine extends StatelessWidget {
  const _AuthorLine({
    required this.api,
    required this.author,
    required this.createdAt,
  });

  final PlatformApi api;
  final PlatformClubAuthor author;
  final String createdAt;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: InkWell(
          onTap: author.userCode <= 0
              ? null
              : () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => PublicUserProfilePage(
                      userCode: author.userCode,
                      api: api,
                    ),
                  ),
                ),
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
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
                        style: const TextStyle(
                          color: Color(0xFF73747A),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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

class _ModerationTag extends StatelessWidget {
  const _ModerationTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: label == '置顶' ? const Color(0xFFE34D52) : _clubRedWash,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Text(
        label,
        style: TextStyle(
          color: label == '置顶' ? Colors.white : _clubRed,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _ImageGrid extends StatelessWidget {
  const _ImageGrid({required this.images, required this.expanded});

  final List<PlatformClubImage> images;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final gallery = images.where((image) => image.url.isNotEmpty).toList();
    final count = expanded || gallery.length <= 4 ? gallery.length : 4;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 112,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        final image = gallery[index];
        final remaining = index == count - 1 ? gallery.length - count : 0;
        return Material(
          borderRadius: BorderRadius.circular(7),
          clipBehavior: Clip.antiAlias,
          color: const Color(0xFFF0F0F2),
          child: InkWell(
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    _ClubGallery(images: gallery, initialPage: index),
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  image.url,
                  fit: BoxFit.cover,
                  cacheWidth: 330,
                  semanticLabel: '帖子图片 ${index + 1}',
                  errorBuilder: (_, _, _) =>
                      const Center(child: Icon(CupertinoIcons.photo)),
                ),
                if (remaining > 0)
                  ColoredBox(
                    color: Colors.black45,
                    child: Center(
                      child: Text(
                        '+$remaining',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ClubGallery extends StatefulWidget {
  const _ClubGallery({required this.images, required this.initialPage});

  final List<PlatformClubImage> images;
  final int initialPage;

  @override
  State<_ClubGallery> createState() => _ClubGalleryState();
}

class _ClubGalleryState extends State<_ClubGallery> {
  late final _controller = PageController(initialPage: widget.initialPage);
  late int _index = widget.initialPage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text('${_index + 1} / ${widget.images.length}'),
    ),
    body: PageView.builder(
      controller: _controller,
      onPageChanged: (index) => setState(() => _index = index),
      itemCount: widget.images.length,
      itemBuilder: (context, index) => InteractiveViewer(
        child: Center(
          child: Image.network(
            widget.images[index].url,
            fit: BoxFit.contain,
            cacheWidth: 2048,
            semanticLabel: '帖子图片 ${index + 1}',
            errorBuilder: (_, _, _) =>
                const Text('图片加载失败', style: TextStyle(color: Colors.white)),
          ),
        ),
      ),
    ),
  );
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
  const _TopicActions({
    required this.topic,
    required this.onComment,
    required this.onRepost,
    required this.onLike,
  });

  final PlatformClubTopic topic;
  final VoidCallback onComment;
  final VoidCallback onRepost;
  final VoidCallback? onLike;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _ActionButton(
          icon: CupertinoIcons.arrow_2_squarepath,
          label: '转发',
          onTap: onRepost,
        ),
      ),
      Expanded(
        child: _ActionButton(
          icon: CupertinoIcons.chat_bubble,
          label: '评论',
          onTap: onComment,
        ),
      ),
      Expanded(
        child: _ActionButton(
          icon: topic.liked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
          label: topic.likeCount > 0 ? '赞 ${topic.likeCount}' : '赞',
          color: topic.liked ? _clubRed : const Color(0xFF595960),
          onTap: onLike,
        ),
      ),
    ],
  );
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
  final VoidCallback? onTap;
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
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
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
  const _ReplyPanel({
    required this.api,
    required this.replies,
    required this.likeState,
    required this.canLike,
    required this.onLike,
  });

  final PlatformApi api;
  final List<PlatformClubReply> replies;
  final PlatformClubLikeState Function(PlatformClubReply) likeState;
  final bool Function(PlatformClubReply) canLike;
  final void Function(PlatformClubReply, bool liked) onLike;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var index = 0; index < replies.length; index++) ...[
          if (index > 0) const Divider(height: 1, color: _clubLine),
          _ReplyTile(
            api: api,
            reply: replies[index],
            like: likeState(replies[index]),
            onLike: canLike(replies[index]) ? onLike : null,
          ),
        ],
      ],
    ),
  );
}

class _ReplyTile extends StatelessWidget {
  const _ReplyTile({
    required this.api,
    required this.reply,
    required this.like,
    required this.onLike,
  });

  final PlatformApi api;
  final PlatformClubReply reply;
  final PlatformClubLikeState like;
  final void Function(PlatformClubReply, bool liked)? onLike;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AuthorLine(api: api, author: reply.author, createdAt: reply.createdAt),
        const SizedBox(height: 8),
        Text(
          reply.body,
          style: const TextStyle(
            color: Color(0xFF3E3E42),
            fontSize: 15,
            height: 1.7,
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: _ActionButton(
            icon: like.liked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
            label: like.count > 0 ? '赞 ${like.count}' : '赞',
            color: like.liked ? _clubRed : null,
            onTap: onLike == null || reply.id <= 0
                ? null
                : () => onLike!(reply, like.liked),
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
