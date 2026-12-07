import 'dart:async';
import 'dart:math' as math;

import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_paragraph_comments.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/login_page.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

part 'paragraph_comment_composer.dart';

const publishedParagraphMismatch = '本章正文已有更新，请刷新正文后重新选择段落';
const _panelWidth = 560.0;
const _panelShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
);

class ParagraphCommentSheet extends StatefulWidget {
  const ParagraphCommentSheet({
    super.key,
    required this.api,
    required this.chapterId,
    required this.quote,
    required this.resolveParagraph,
    required this.onCountChanged,
    required this.onStale,
    this.onRefreshChapter,
  });

  final PlatformApi api;
  final int chapterId;
  final String quote;
  final Future<PlatformParagraph> Function() resolveParagraph;
  final ValueChanged<int> onCountChanged;
  final VoidCallback onStale;
  final Future<void> Function()? onRefreshChapter;

  @override
  State<ParagraphCommentSheet> createState() => _ParagraphCommentSheetState();
}

class _ParagraphCommentSheetState extends State<ParagraphCommentSheet> {
  final _scroll = ScrollController();
  final _items = <PlatformParagraphComment>[];
  PlatformParagraph? _paragraph;
  int? _before;
  int? _total;
  String _draft = '';
  String? _loadError;
  String? _actionError;
  bool _loading = false;
  bool _deleting = false;
  bool _stale = false;
  bool _needsLogin = !PlatformSession.isLoggedIn;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool older = false}) async {
    if (_loading || _deleting) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final paragraph = _paragraph ?? await widget.resolveParagraph();
      if (!mounted) return;
      final page = await widget.api.paragraphComments(
        widget.chapterId,
        paragraph,
        before: older ? _before : null,
      );
      if (!mounted) return;
      if (!older) _items.clear();
      _items.addAll(page.comments);
      _before = page.nextBefore;
      _paragraph = paragraph;
      _updateCount(
        page.total ??
            (_before == null
                ? _items.length
                : math.max(_total ?? paragraph.count, _items.length)),
      );
    } on PlatformApiException catch (error) {
      if (!mounted) return;
      _loadError = error.message;
      if (error.code == 409) _markStale();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _updateCount(int count) {
    _total = count;
    widget.onCountChanged(count);
  }

  Future<void> _signIn() async {
    final signedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );
    if (!mounted || signedIn != true) return;
    setState(() {
      _needsLogin = false;
      _actionError = null;
    });
    await _load();
  }

  Future<void> _openComposer() async {
    final paragraph = _paragraph;
    if (paragraph == null || _loading || _deleting) return;
    final interruption = await showModalBottomSheet<PlatformApiException>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black45,
      constraints: const BoxConstraints(maxWidth: _panelWidth),
      builder: (_) => _ParagraphCommentComposer(
        quote: widget.quote,
        initialText: _draft,
        onDraftChanged: (text) => _draft = text,
        onSend: (text) async {
          final comment = await widget.api.postParagraphComment(
            widget.chapterId,
            paragraph,
            text,
          );
          if (!mounted) return;
          setState(() {
            _draft = '';
            _actionError = null;
            _items.insert(0, comment);
            _updateCount((_total ?? paragraph.count) + 1);
          });
          if (_scroll.hasClients) _scroll.jumpTo(0);
        },
      ),
    );
    if (mounted && interruption != null) {
      setState(() => _handleActionError(interruption));
    }
  }

  Future<void> _openCommentActions(PlatformParagraphComment item) async {
    final paragraph = _paragraph;
    if (paragraph == null || _loading || _deleting) return;
    final remove = await showModalBottomSheet<bool>(
      context: context,
      shape: _panelShape,
      backgroundColor: Theme.of(context).colorScheme.surface,
      constraints: const BoxConstraints(maxWidth: _panelWidth),
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('删除这条段评'),
                textColor: Theme.of(context).colorScheme.error,
                iconColor: Theme.of(context).colorScheme.error,
                onTap: () => Navigator.pop(context, true),
              ),
              ListTile(
                leading: const Icon(Icons.close_rounded),
                title: const Text('取消'),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || remove != true) return;
    setState(() {
      _deleting = true;
      _actionError = null;
    });
    try {
      await widget.api.deleteParagraphComment(
        widget.chapterId,
        paragraph,
        item.id,
      );
      if (!mounted) return;
      _items.removeWhere((comment) => comment.id == item.id);
      _updateCount(math.max(0, (_total ?? paragraph.count) - 1));
    } on PlatformApiException catch (error) {
      if (mounted) _handleActionError(error);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
    if (mounted && _items.isEmpty && _before != null) await _load(older: true);
  }

  void _handleActionError(PlatformApiException error) {
    _actionError = error.message;
    if (error.unauthorized) _needsLogin = true;
    if (error.code == 409) _markStale();
  }

  void _markStale() {
    _paragraph = null;
    _stale = true;
    _items.clear();
    _before = null;
    _total = null;
    _actionError = null;
    _loadError = publishedParagraphMismatch;
    widget.onStale();
  }

  Future<void> _refreshChapter() async {
    final refresh = widget.onRefreshChapter;
    if (refresh == null || _loading) return;
    setState(() => _loading = true);
    try {
      await refresh();
      if (mounted) Navigator.pop(context);
    } on PlatformApiException catch (error) {
      _loadError = error.message;
    } catch (_) {
      _loadError = '正文刷新失败，请重试';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = _total;
    final canAct = !_loading && !_deleting;
    return PopScope(
      canPop: !_deleting,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 60,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 56),
                    child: Text(
                      total == null ? '段评' : '$total 条段评',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      child: IconButton(
                        tooltip: '收起段评',
                        onPressed: _deleting
                            ? null
                            : () => Navigator.pop(context),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _commentList(theme, canAct)),
            if (_deleting) const LinearProgressIndicator(minHeight: 2),
            if (_actionError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
                child: Text(
                  _actionError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ),
            if (_paragraph != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Material(
                  color: _commentInsetColor(colors),
                  borderRadius: BorderRadius.circular(28),
                  child: ListTile(
                    dense: true,
                    shape: const StadiumBorder(),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 17),
                    title: Text(
                      _needsLogin ? '登录后写段评' : '写段评…',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    trailing: Icon(
                      _needsLogin ? Icons.login_rounded : Icons.edit_outlined,
                      size: 19,
                      color: colors.onSurfaceVariant,
                    ),
                    onTap: canAct
                        ? (_needsLogin ? _signIn : _openComposer)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _commentList(ThemeData theme, bool canAct) {
    final colors = theme.colorScheme;
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ParagraphQuote(widget.quote),
                if (_items.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 5),
                    child: Text(
                      '最新',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      width: 20,
                      height: 2,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: _emptyState(theme)),
          )
        else ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            sliver: SliverList.builder(
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                return _ParagraphCommentRow(
                  key: ValueKey(item.id),
                  item: item,
                  isMine: !_needsLogin && item.isMine,
                  onActions: canAct ? () => _openCommentActions(item) : null,
                );
              },
            ),
          ),
          if (_before != null)
            SliverToBoxAdapter(
              child: Center(
                child: TextButton(
                  onPressed: canAct ? () => _load(older: true) : null,
                  child: Text(
                    _loadError != null
                        ? '加载失败，点此重试'
                        : _loading
                        ? '加载中…'
                        : '加载更多段评',
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _emptyState(ThemeData theme) {
    if (_loading) {
      return const SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final error = _loadError;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            error ?? '这段还没有评论',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (error != null)
            TextButton(
              onPressed: !_stale
                  ? () => _load(older: _before != null)
                  : widget.onRefreshChapter != null
                  ? _refreshChapter
                  : () => Navigator.pop(context),
              child: Text(
                !_stale
                    ? '重试'
                    : widget.onRefreshChapter != null
                    ? '刷新正文'
                    : '返回阅读',
              ),
            ),
        ],
      ),
    );
  }
}

class _ParagraphQuote extends StatelessWidget {
  const _ParagraphQuote(this.text, {this.maxLines = 3});

  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _commentInsetColor(colors),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
        child: Text(
          text,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.55,
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _ParagraphCommentRow extends StatelessWidget {
  const _ParagraphCommentRow({
    super.key,
    required this.item,
    required this.isMine,
    this.onActions,
  });

  final PlatformParagraphComment item;
  final bool isMine;
  final VoidCallback? onActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nickname = item.author.trim();
    final name = nickname.isEmpty ? '读者' : nickname;
    final time = _commentTimeLabel(item.createdAt);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 0, 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _CommentAvatar(
              url: item.avatar,
              initial: name.characters.first,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 32),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isMine) ...[
                        const SizedBox(width: 6),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            child: Text(
                              '我',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '段评操作',
                          onPressed: onActions,
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 19,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  item.text,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                ),
                if (time != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Text(
                      time,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentAvatar extends StatelessWidget {
  const _CommentAvatar({required this.url, required this.initial});

  final String url;
  final String initial;

  @override
  Widget build(BuildContext context) {
    const size = 40.0;
    final colors = Theme.of(context).colorScheme;
    final avatar = Uri.tryParse(url.trim());
    final fallback = ColoredBox(
      color: colors.secondaryContainer,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: colors.onSecondaryContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child:
            avatar != null &&
                avatar.host.isNotEmpty &&
                (avatar.scheme == 'http' || avatar.scheme == 'https')
            ? Image.network(
                avatar.toString(),
                fit: BoxFit.cover,
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .ceil(),
                excludeFromSemantics: true,
                frameBuilder: (_, child, frame, synchronous) =>
                    synchronous || frame != null ? child : fallback,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      ),
    );
  }
}

Color _commentInsetColor(ColorScheme colors) =>
    Color.alphaBlend(colors.onSurface.withValues(alpha: 0.06), colors.surface);

String? _commentTimeLabel(String value) {
  // 站点旧时间字段是北京时间。带时区的新值按自身时区解析。
  final timestamp = value.trim();
  final date = DateTime.tryParse(
    timestamp.length == 19 && timestamp.contains(' ')
        ? '$timestamp+08:00'
        : timestamp,
  )?.toLocal();
  if (date == null || date.year < 1000) return null;
  final now = DateTime.now();
  final age = now.difference(date);
  if (age.inSeconds >= -60 && age.inMinutes < 1) return '刚刚';
  if (!age.isNegative && age.inHours < 1) return '${age.inMinutes} 分钟前';
  if (!age.isNegative && age.inHours < 24) return '${age.inHours} 小时前';
  return DateFormat(
    date.year == now.year ? 'M月d日 HH:mm' : 'yyyy年M月d日',
  ).format(date);
}
