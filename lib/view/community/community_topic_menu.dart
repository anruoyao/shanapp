import 'package:book/common/app_colors.dart';
import 'package:book/event/event.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum _TopicAction { copyLink, delete }

class ClubTopicMenuButton extends StatefulWidget {
  const ClubTopicMenuButton({
    required this.api,
    required this.topic,
    required this.onStale,
    super.key,
  });

  final PlatformApi api;
  final PlatformClubTopic topic;
  final VoidCallback onStale;

  @override
  State<ClubTopicMenuButton> createState() => _ClubTopicMenuButtonState();
}

class _ClubTopicMenuButtonState extends State<ClubTopicMenuButton> {
  bool _open = false;
  bool _deleting = false;

  bool _isOwner(PlatformClubTopic topic, PlatformAccount? account) =>
      account != null &&
      topic.author.userCode == account.id &&
      topic.canDelete &&
      topic.version > 0;

  Future<void> _showMenu() async {
    if (_open) return;
    _open = true;
    final topic = widget.topic;
    final account = PlatformSession.account;
    final revision = PlatformSession.revision;
    final canDelete = _isOwner(topic, account);
    final api = widget.api;
    bool stillAuthor() =>
        PlatformSession.revision == revision &&
        PlatformSession.account == account &&
        widget.api == api &&
        widget.topic.id == topic.id &&
        _isOwner(widget.topic, account);
    try {
      final action = await showModalBottomSheet<_TopicAction>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: AppPalette.of(context).sheet,
        builder: (context) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: Text(
                    '帖子操作',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.link_rounded),
                  title: const Text('复制帖子链接'),
                  onTap: () => Navigator.pop(context, _TopicAction.copyLink),
                ),
                if (canDelete)
                  ListTile(
                    iconColor: Theme.of(context).colorScheme.error,
                    textColor: Theme.of(context).colorScheme.error,
                    leading: const Icon(Icons.delete_outline_rounded),
                    title: const Text('删除帖子'),
                    onTap: () => Navigator.pop(context, _TopicAction.delete),
                  ),
              ],
            ),
          ),
        ),
      );
      if (!mounted || action == null) return;
      if (action == _TopicAction.copyLink) {
        final link = Uri.parse(
          PlatformConfig.webBase,
        ).resolve('/club/t/${topic.id}/');
        await Clipboard.setData(ClipboardData(text: link.toString()));
        if (mounted) _message('已复制帖子链接');
        return;
      }
      if (account == null || !stillAuthor()) {
        _message('登录状态或帖子已变化，请刷新后再试');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('删除这篇帖子？'),
          content: const Text('删除后，这篇帖子及其回复将不再公开，无法在 App 中恢复。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              child: const Text('确认删除'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      if (!stillAuthor()) {
        _message('登录状态或帖子已变化，请刷新后再试');
        return;
      }
      if (widget.topic.version != topic.version) {
        _message('帖子已更新，请查看最新内容后再试');
        return;
      }
      setState(() => _deleting = true);
      await api.deleteClubTopic(
        account,
        topicId: topic.id,
        version: topic.version,
      );
      // The mutation is public even if its originating widget disappeared.
      eventBus.fire(ClubTopicDeleted(topic.id, topic.author.userCode));
      if (mounted && PlatformSession.revision == revision) _message('帖子已删除');
    } on PlatformApiException catch (error) {
      if (!mounted || PlatformSession.revision != revision) return;
      _message(error.unauthorized ? '登录已失效，请重新登录' : error.message);
      if (error.code == 404 || error.code == 409) widget.onStale();
    } on PlatformException {
      if (mounted) _message('无法复制帖子链接');
    } finally {
      _open = false;
      if (mounted && _deleting) setState(() => _deleting = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: _deleting ? '正在删除帖子' : '更多帖子操作',
    onPressed: _deleting ? null : _showMenu,
    icon: _deleting
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.more_horiz_rounded),
  );
}
