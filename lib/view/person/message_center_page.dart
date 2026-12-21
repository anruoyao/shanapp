import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/community/community_page.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:book/view/person/login_page.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Native inbox for community notifications and platform messages.
class MessageCenterPage extends StatefulWidget {
  const MessageCenterPage({super.key, this.api});

  final PlatformApi? api;

  @override
  State<MessageCenterPage> createState() => _MessageCenterPageState();
}

class _MessageCenterPageState extends State<MessageCenterPage>
    with SingleTickerProviderStateMixin {
  PlatformApi get _api => widget.api ?? PlatformApi.instance;

  late final TabController _tabs;
  PlatformAccount? _account;
  String _type = 'all';
  List<PlatformMessage> _items = const [];
  String? _next;
  int _unreadCount = 0;
  PlatformMessageCounts _counts = const PlatformMessageCounts();
  bool _busy = false;
  String? _error;
  int _requestGeneration = 0;
  final Set<String> _locallyRead = <String>{};

  bool get _isCurrent => mounted && _account == PlatformSession.account;

  @override
  void initState() {
    super.initState();
    _account = PlatformSession.account;
    PlatformSession.changes.addListener(_sessionChanged);
    _tabs = TabController(length: 3, vsync: this)..addListener(_onTabChanged);
    _load(reset: true);
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_sessionChanged);
    _tabs
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  void _sessionChanged() {
    if (!mounted) return;
    _requestGeneration++;
    final current = PlatformSession.account;
    if (_account == null && current != null) {
      _load(reset: true);
    } else if (current != _account) {
      setState(() => _busy = false);
    } else {
      setState(() {});
    }
  }

  Future<void> _login() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );
  }

  void _onTabChanged() {
    if (_tabs.indexIsChanging) return;
    final next = const ['all', 'likes', 'comments'][_tabs.index];
    if (next == _type) return;
    setState(() => _type = next);
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    final account = PlatformSession.account;
    final generation = reset ? ++_requestGeneration : _requestGeneration;
    if (account == null) {
      if (mounted) {
        setState(() {
          _account = null;
          _items = const [];
          _next = null;
          _error = null;
        });
      }
      return;
    }
    if (_busy && !reset) return;
    final cursor = reset ? null : _next;
    if (!reset && (cursor == null || cursor.isEmpty)) return;
    setState(() {
      _account = account;
      _busy = true;
      _error = null;
      if (reset) {
        _items = const [];
        _next = null;
      }
    });
    try {
      final page = await _api.messages(account, cursor: cursor, type: _type);
      if (!_isCurrent || generation != _requestGeneration) return;
      setState(() {
        _items = reset ? page.items : [..._items, ...page.items];
        _next = page.next;
        _unreadCount = page.unreadCount;
        _counts = page.counts;
      });
    } on PlatformApiException catch (error) {
      if (_isCurrent && generation == _requestGeneration) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && _isCurrent && generation == _requestGeneration) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _read(PlatformMessage item) async {
    final account = _account;
    if (account == null ||
        !_isCurrent ||
        item.read ||
        _locallyRead.contains(item.id)) {
      return;
    }
    _locallyRead.add(item.id);
    setState(() {
      _unreadCount = _unreadCount > 0 ? _unreadCount - 1 : 0;
    });
    try {
      await _api.markMessageRead(account, item.id);
    } on PlatformApiException catch (error) {
      if (_isCurrent) {
        _locallyRead.remove(item.id);
        setState(() {
          _unreadCount++;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _openMessage(PlatformMessage item) async {
    await _read(item);
    if (!mounted || !_isCurrent) return;
    final topicId = _topicId(item);
    if (topicId == null) {
      final target = PlatformConfig.resolveMediaUrl(
        item.targetUrl.isNotEmpty ? item.targetUrl : item.url,
      );
      final uri = Uri.tryParse(target);
      if (uri != null &&
          await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
        return;
      }
      if (mounted) authorMessage(context, '这条消息暂时没有可打开的详情');
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommunityTopicPage(topicId: topicId, api: _api),
      ),
    );
  }

  int? _topicId(PlatformMessage item) {
    final targetType = item.targetType.toLowerCase();
    final referenceType = item.referenceType.toLowerCase();
    int? parse(String value) {
      final id = int.tryParse(value);
      return id == null || id <= 0 ? null : id;
    }

    // A reply/comment normally targets the reply and references its topic.
    if (targetType == 'topic') return parse(item.targetId);
    if (targetType == 'reply' && referenceType == 'topic') {
      return parse(item.referenceId);
    }
    if (targetType == 'repost' || targetType == 'repost_reply') return null;
    // Older inbox rows only supplied target_id; community event IDs are
    // otherwise indistinguishable from a topic here, so prefer opening it.
    if (targetType.isEmpty || targetType == 'post') {
      return parse(item.targetId);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final changed = _account != null && _account != PlatformSession.account;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: Row(
          children: [
            const Text('消息'),
            if (_unreadCount > 0) ...[
              const SizedBox(width: 8),
              _Badge(text: '$_unreadCount'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('返回'),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _busy ? null : () => _load(reset: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: changed || _account == null
            ? null
            : TabBar(
                controller: _tabs,
                tabs: [
                  _tab('全部', _counts.all),
                  _tab('赞与收藏', _counts.likes),
                  _tab('评论', _counts.comments),
                ],
              ),
      ),
      body: SafeArea(
        child: changed
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: AuthorNotice(
                  icon: Icons.lock_outline,
                  message: '登录账号已变更，请返回后重新打开消息中心。',
                ),
              )
            : _account == null
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: AuthorNotice(
                  icon: Icons.login_outlined,
                  message: '登录后查看消息。',
                  action: FilledButton(
                    onPressed: _login,
                    child: const Text('登录'),
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: () => _load(reset: true),
                child: _body(p),
              ),
      ),
    );
  }

  Tab _tab(String label, int count) => Tab(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        if (count > 0) ...[
          const SizedBox(width: 4),
          _Badge(text: '$count', compact: true),
        ],
      ],
    ),
  );

  Widget _body(AppPalette p) {
    if (_busy && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          AuthorNotice(
            icon: Icons.sync_problem_outlined,
            message: _error!,
            action: OutlinedButton(
              onPressed: _busy ? null : () => _load(reset: true),
              child: const Text('重新加载'),
            ),
          ),
        ],
      );
    }
    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          SizedBox(height: 70),
          AuthorNotice(icon: Icons.notifications_none, message: '暂无消息'),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      itemCount: _items.length + (_next?.isNotEmpty == true ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 7),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return OutlinedButton(
            onPressed: _busy ? null : () => _load(reset: false),
            child: Text(_busy ? '正在加载…' : '加载更多'),
          );
        }
        final item = _items[index];
        final read = item.read || _locallyRead.contains(item.id);
        return _MessageTile(
          item: item,
          read: read,
          palette: p,
          onTap: () => _openMessage(item),
        );
      },
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({
    required this.item,
    required this.read,
    required this.palette,
    required this.onTap,
  });

  final PlatformMessage item;
  final bool read;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = item.title.isNotEmpty
        ? item.title
        : item.nickname.isNotEmpty
        ? item.nickname
        : _typeLabel(item.type);
    final detail = _detailText(item, title);
    final target = item.targetUrl.isNotEmpty ? item.targetUrl : item.url;
    return AuthorPanel(
      padding: EdgeInsets.zero,
      child: ListTile(
        onTap: onTap,
        leading: _avatar(item.headpic),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: read ? FontWeight.normal : FontWeight.w700,
                  color: palette.ink,
                ),
              ),
            ),
            if (!read)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(left: 6),
                decoration: BoxDecoration(
                  color: palette.sectionAccent,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (detail.isNotEmpty)
                Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(
                [
                  if (item.createdAt.isNotEmpty) item.createdAt,
                  if (target.isNotEmpty) '查看详情',
                ].join(' · '),
                style: TextStyle(fontSize: 12, color: palette.inkTertiary),
              ),
            ],
          ),
        ),
        isThreeLine: detail.isNotEmpty,
        trailing: const Icon(Icons.chevron_right, size: 18),
      ),
    );
  }

  Widget _avatar(String url) {
    final resolved = PlatformConfig.resolveMediaUrl(url);
    if (resolved.isEmpty) {
      return CircleAvatar(
        backgroundColor: palette.accentSoft,
        child: Icon(Icons.notifications_none, color: palette.accent),
      );
    }
    return CircleAvatar(backgroundImage: NetworkImage(resolved));
  }

  String _detailText(PlatformMessage message, String title) {
    final candidates = [message.actionText, message.body, message.excerpt];
    for (final value in candidates) {
      final text = value.trim();
      if (text.isNotEmpty && text != title.trim()) return text;
    }
    return '';
  }

  String _typeLabel(String type) => switch (type) {
    'likes' || 'like' => '赞与收藏',
    'comments' || 'comment' => '评论消息',
    'follows' || 'follow' => '关注消息',
    _ => '系统消息',
  };
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, this.compact = false});

  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: compact ? 16 : 20),
    padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6, vertical: 1),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.error,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: Colors.white,
        fontSize: compact ? 10 : 11,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
