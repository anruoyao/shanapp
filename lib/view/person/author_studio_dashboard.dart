import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// The author's compact "Mine" landing tab.
///
/// The parent owns navigation, the selected book, the account snapshot and the
/// page chrome.  This widget only requests the selected work's seven-day
/// summary while it is visible.  In particular, it does not silently bind a
/// request to [PlatformSession.account] after the page has been opened: the
/// captured account is checked again before a response is committed.
class StudioMineTab extends StatefulWidget {
  const StudioMineTab({
    super.key,
    required this.api,
    required this.account,
    required this.user,
    required this.overview,
    required this.selectedBook,
    required this.active,
    required this.onSelect,
    required this.onOpenWork,
    required this.onOpenWorks,
    required this.onCreate,
    required this.onOpenCalendar,
    required this.onOpenData,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformUser? user;
  final PlatformAuthorOverview overview;
  final PlatformAuthorBook? selectedBook;
  final bool active;
  final ValueChanged<PlatformAuthorBook> onSelect;
  final ValueChanged<PlatformAuthorBook> onOpenWork;
  final VoidCallback onOpenWorks;
  final VoidCallback onCreate;
  final VoidCallback onOpenCalendar;
  final VoidCallback onOpenData;

  @override
  State<StudioMineTab> createState() => _StudioMineTabState();
}

class _StudioMineTabState extends State<StudioMineTab> {
  PlatformAuthorMetrics? _metrics;
  Object? _error;
  bool _busy = false;
  int _requestId = 0;

  PlatformAuthorBook? get _book =>
      widget.selectedBook ??
      (widget.overview.books.isEmpty ? null : widget.overview.books.first);

  @override
  void initState() {
    super.initState();
    // Keep network work lazy until the shell has selected this tab.
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMetrics());
    }
  }

  @override
  void didUpdateWidget(covariant StudioMineTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final accountChanged = oldWidget.account != widget.account;
    final bookChanged = oldWidget.selectedBook?.id != widget.selectedBook?.id;

    if (!widget.active) {
      if (oldWidget.active || accountChanged || bookChanged) _clearMetrics();
      return;
    }
    if (accountChanged || bookChanged || !oldWidget.active) {
      _loadMetrics();
    }
  }

  void _clearMetrics() {
    _requestId++;
    if (!mounted) return;
    setState(() {
      _metrics = null;
      _error = null;
      _busy = false;
    });
  }

  Future<void> _loadMetrics() async {
    final book = _book;
    if (!mounted ||
        !widget.active ||
        book == null ||
        widget.account.token.isEmpty) {
      if (book == null && _metrics != null) _clearMetrics();
      return;
    }

    final owner = widget.account;
    final requestId = ++_requestId;
    setState(() {
      _busy = true;
      _error = null;
      _metrics = null;
    });

    try {
      // Pass the captured token explicitly.  Never use the mutable session
      // token for an in-flight author request.
      final result = await widget.api.authorMetrics(
        owner,
        book.id,
        range: '7d',
      );
      if (_canCommit(requestId, owner, book.id)) {
        setState(() => _metrics = result);
      }
    } on Object catch (error) {
      if (_canCommit(requestId, owner, book.id)) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _busy = false);
      }
    }
  }

  bool _canCommit(int requestId, PlatformAccount owner, int bookId) {
    return mounted &&
        widget.active &&
        requestId == _requestId &&
        widget.account == owner &&
        _book?.id == bookId &&
        PlatformSession.account == owner;
  }

  @override
  Widget build(BuildContext context) {
    final books = widget.overview.books;
    final selected = _book;

    return ListView(
      // The profile card supplies its own fixed, calm header color; the shell
      // stays a neutral surface so scrolling does not expose a gradient.
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _ProfileSummary(
          user: widget.user,
          overview: widget.overview,
          onTap: widget.onOpenWorks,
        ),
        const SizedBox(height: 16),
        _StudioCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionHeader(title: '作品数据', trailing: '近7日数据'),
              const SizedBox(height: 16),
              if (books.isEmpty)
                _EmptyWork(onCreate: widget.onCreate)
              else ...[
                _BookPickerRow(
                  books: books,
                  selected: selected,
                  onSelect: widget.onSelect,
                  onOpen: selected == null
                      ? null
                      : () => widget.onOpenWork(selected),
                ),
                const SizedBox(height: 17),
                if (_busy && _metrics == null && _error == null)
                  const _MetricsPreviewSkeleton()
                else if (_error != null) ...[
                  _InlineError(
                    message: _error.toString(),
                    onRetry: _busy ? null : _loadMetrics,
                  ),
                ] else if (_metrics != null)
                  _MetricsGrid(metrics: _metrics!)
                else
                  _UnavailableMetrics(
                    message: widget.active ? '近7日数据暂不可用' : '进入此页后加载近7日数据',
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _StudioCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(title: '创作服务'),
              const SizedBox(height: 14),
              _ServiceGrid(
                onOpenWorks: widget.onOpenWorks,
                onCreate: widget.onCreate,
                onOpenCalendar: widget.onOpenCalendar,
                onOpenData: widget.onOpenData,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricsPreviewSkeleton extends StatelessWidget {
  const _MetricsPreviewSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    child: GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 5,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 14,
        mainAxisExtent: 53,
      ),
      itemBuilder: (_, _) => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SkeletonBox(width: 60, height: 18, radius: 7),
          SizedBox(height: 5),
          SkeletonBox(width: 45, height: 12, radius: 6),
        ],
      ),
    ),
  );
}

/// Per-work data index. It uses only stable overview fields on each card and
/// leaves all trend/earnings requests behind explicit detail actions.
class StudioDataTab extends StatelessWidget {
  const StudioDataTab({
    super.key,
    required this.books,
    required this.selectedBook,
    required this.onSelect,
    required this.onOpenMetrics,
    required this.onOpenDailyEarnings,
    required this.onOpenMonthlyEarnings,
  });

  final List<PlatformAuthorBook> books;
  final PlatformAuthorBook? selectedBook;
  final ValueChanged<PlatformAuthorBook> onSelect;
  final ValueChanged<PlatformAuthorBook> onOpenMetrics;
  final ValueChanged<PlatformAuthorBook> onOpenDailyEarnings;
  final ValueChanged<PlatformAuthorBook> onOpenMonthlyEarnings;

  @override
  Widget build(BuildContext context) {
    final selected = selectedBook ?? (books.isEmpty ? null : books.first);
    final p = StudioPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '作品数据',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 22,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '选择一项，查看阅读趋势或收益明细',
                      style: TextStyle(color: p.secondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${books.length} 部',
                style: TextStyle(color: p.secondary, fontSize: 12),
              ),
            ],
          ),
        ),
        if (books.isEmpty)
          _StudioCard(child: const _DataEmpty())
        else
          for (final book in books)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _WorkInsightCard(
                book: book,
                selected: book.id == selected?.id,
                onOpenMetrics: () {
                  onSelect(book);
                  onOpenMetrics(book);
                },
                onOpenDailyEarnings: () {
                  onSelect(book);
                  onOpenDailyEarnings(book);
                },
                onOpenMonthlyEarnings: () {
                  onSelect(book);
                  onOpenMonthlyEarnings(book);
                },
              ),
            ),
      ],
    );
  }
}

class _WorkInsightCard extends StatelessWidget {
  const _WorkInsightCard({
    required this.book,
    required this.selected,
    required this.onOpenMetrics,
    required this.onOpenDailyEarnings,
    required this.onOpenMonthlyEarnings,
  });

  final PlatformAuthorBook book;
  final bool selected;
  final VoidCallback onOpenMetrics;
  final VoidCallback onOpenDailyEarnings;
  final VoidCallback onOpenMonthlyEarnings;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected ? p.accent.withValues(alpha: .36) : p.line,
        ),
        boxShadow: p.isDark
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .035),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: PicWidget(
                    book.cover,
                    width: 44,
                    height: 60,
                    radius: 8,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        book.statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.secondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.softAccent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '当前作品',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.inset,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: _BookBaseMetric(
                        value: '${book.chapterCount}',
                        label: '章节',
                      ),
                    ),
                    Container(width: 1, height: 28, color: p.line),
                    Expanded(
                      child: _BookBaseMetric(
                        value: _compactNumber(book.wordCount),
                        label: '总字数',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: _InsightShortcut(
                    title: '每日数据',
                    subtitle: '阅读趋势',
                    icon: CupertinoIcons.chart_bar,
                    semanticsLabel: '${book.title}，每日数据，查看阅读与互动趋势',
                    onTap: onOpenMetrics,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: _InsightShortcut(
                    title: '日收益',
                    subtitle: '收益估算',
                    icon: CupertinoIcons.money_yen,
                    semanticsLabel: '${book.title}，每日收益估算',
                    onTap: onOpenDailyEarnings,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: _InsightShortcut(
                    title: '月稿费',
                    subtitle: '月度汇总',
                    icon: CupertinoIcons.calendar_today,
                    semanticsLabel: '${book.title}，每月稿费估算',
                    onTap: onOpenMonthlyEarnings,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BookBaseMetric extends StatelessWidget {
  const _BookBaseMetric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: p.ink,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(color: p.secondary, fontSize: 11)),
      ],
    );
  }
}

class _InsightShortcut extends StatelessWidget {
  const _InsightShortcut({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.semanticsLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Semantics(
      button: true,
      label: semanticsLabel,
      hint: '打开详细数据页',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: p.inset,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: p.accent, size: 21),
                  const SizedBox(height: 5),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.secondary, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileSummary extends StatelessWidget {
  const _ProfileSummary({
    required this.user,
    required this.overview,
    required this.onTap,
  });

  final PlatformUser? user;
  final PlatformAuthorOverview overview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final name = user?.displayName.trim().isNotEmpty == true
        ? user!.displayName.trim()
        : '作者';
    final avatar = PlatformConfig.resolveMediaUrl(user?.avatar ?? '');
    final meta = <String>[
      '累计字数 ${_compactNumber(overview.wordCount)}',
      '作品 ${overview.bookCount}',
      if (_daysSince(user?.createdAt) case final days?) '加入书盟$days天',
      if (user?.group.trim().isNotEmpty == true) user!.group.trim(),
    ];

    return Semantics(
      button: true,
      label: '$name，${meta.join('，')}，打开作品列表',
      onTap: onTap,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Row(
            children: [
              ClipOval(
                child: avatar.isEmpty
                    ? Image.asset(
                        'images/fu.png',
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      )
                    : PicWidget(avatar, width: 56, height: 56, radius: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      meta.join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.secondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: .7),
                  shape: BoxShape.circle,
                ),
                child: const Padding(
                  padding: EdgeInsets.all(7),
                  child: Icon(Icons.chevron_right, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: p.ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null)
          Text(trailing!, style: TextStyle(color: p.muted, fontSize: 13)),
      ],
    );
  }
}

class _StudioCard extends StatelessWidget {
  const _StudioCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: p.isDark
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .035),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 17),
        child: child,
      ),
    );
  }
}

class _BookPickerRow extends StatelessWidget {
  const _BookPickerRow({
    required this.books,
    required this.selected,
    required this.onSelect,
    this.onOpen,
  });

  final List<PlatformAuthorBook> books;
  final PlatformAuthorBook? selected;
  final ValueChanged<PlatformAuthorBook> onSelect;
  final VoidCallback? onOpen;

  Future<void> _openPicker(
    BuildContext context,
    PlatformAuthorBook selected,
  ) async {
    final p = StudioPalette.of(context);
    final index = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              child: Text(
                '选择作品',
                style: TextStyle(
                  color: p.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .62,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: books.length,
                separatorBuilder: (_, _) => const SizedBox(height: 7),
                itemBuilder: (context, index) {
                  final candidate = books[index];
                  final active = candidate.id == selected.id;
                  return Material(
                    color: active ? p.softAccent : p.background,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
                      minVerticalPadding: 8,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: PicWidget(
                          candidate.cover,
                          width: 42,
                          height: 56,
                          radius: 7,
                        ),
                      ),
                      title: Text(
                        candidate.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${candidate.wordCount}字 · ${candidate.statusLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: active
                          ? Icon(Icons.check_circle, color: p.accent)
                          : Icon(Icons.circle_outlined, color: p.muted),
                      onTap: () => Navigator.of(context).pop(index),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (index != null && index >= 0 && index < books.length) {
      onSelect(books[index]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final book = selected ?? (books.isEmpty ? null : books.first);
    if (book == null) return const SizedBox.shrink();

    final title = Text(
      book.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w600),
    );
    final details = Text(
      '累计${book.wordCount}字 · ${book.statusLabel}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: p.secondary, fontSize: 12),
    );

    return Row(
      children: [
        PicWidget(book.cover, width: 52, height: 70, radius: 5),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            onTap: books.length < 2 ? onOpen : () => _openPicker(context, book),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, const SizedBox(height: 6), details],
              ),
            ),
          ),
        ),
        if (books.length > 1)
          Semantics(
            button: true,
            label: '选择作品，当前为${book.title}',
            child: IconButton(
              tooltip: '选择作品',
              onPressed: () => _openPicker(context, book),
              icon: Icon(Icons.expand_more_rounded, color: p.ink, size: 24),
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                shape: const CircleBorder(),
              ),
            ),
          ),
        if (onOpen != null)
          IconButton(
            tooltip: '打开作品管理',
            onPressed: onOpen,
            icon: Icon(Icons.chevron_right, color: p.ink),
          ),
      ],
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.metrics});

  final PlatformAuthorMetrics metrics;

  bool _available(String key) =>
      metrics.availability[key]?.available ?? metrics.available;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final cells = <({String label, String value, bool available})>[
      (
        label: '订阅读者人次',
        value: '${metrics.summary.readers}',
        available: _available('readers'),
      ),
      (
        label: '访客',
        value: '${metrics.summary.visitors}',
        available: _available('visitors'),
      ),
      (
        label: '评论次数',
        value: '${metrics.summary.comments}',
        available: _available('comments'),
      ),
      (
        label: '收藏人数',
        value: '${metrics.summary.favorites}',
        available: _available('favorites'),
      ),
      (
        label: '收益预估',
        value: '¥${_money(metrics.summary.revenue)}',
        available: _available('revenue'),
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: cells.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 14,
        mainAxisExtent: 53,
      ),
      itemBuilder: (context, index) {
        final cell = cells[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              cell.available ? cell.value : '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.ink,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              cell.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
          ],
        );
      },
    );
  }
}

class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({
    required this.onOpenWorks,
    required this.onCreate,
    required this.onOpenCalendar,
    required this.onOpenData,
  });

  final VoidCallback onOpenWorks;
  final VoidCallback onCreate;
  final VoidCallback onOpenCalendar;
  final VoidCallback onOpenData;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final services = <({IconData icon, String title, VoidCallback onTap})>[
      (icon: Icons.menu_book_outlined, title: '作品列表', onTap: onOpenWorks),
      (icon: Icons.edit_note_outlined, title: '新建作品', onTap: onCreate),
      (
        icon: Icons.calendar_month_outlined,
        title: '创作日历',
        onTap: onOpenCalendar,
      ),
      (icon: Icons.insights_outlined, title: '数据中心', onTap: onOpenData),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: services.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 4,
        mainAxisSpacing: 10,
        mainAxisExtent: 64,
      ),
      itemBuilder: (context, index) {
        final service = services[index];
        return Semantics(
          button: true,
          label: service.title,
          child: InkResponse(
            onTap: service.onTap,
            radius: 28,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(service.icon, color: p.ink, size: 27),
                const SizedBox(height: 8),
                Text(
                  service.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.ink, fontSize: 12),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EmptyWork extends StatelessWidget {
  const _EmptyWork({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('还没有作品', style: TextStyle(color: p.secondary, fontSize: 14)),
        const SizedBox(height: 10),
        SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: const Text('新建作品'),
          ),
        ),
      ],
    );
  }
}

class _DataEmpty extends StatelessWidget {
  const _DataEmpty();

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Text('暂无作品数据', style: TextStyle(color: p.secondary, fontSize: 14)),
    );
  }
}

class _UnavailableMetrics extends StatelessWidget {
  const _UnavailableMetrics({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(message, style: TextStyle(color: p.muted, fontSize: 13)),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            message,
            style: TextStyle(color: p.danger, fontSize: 13, height: 1.35),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(onPressed: onRetry, child: const Text('重试')),
      ],
    );
  }
}

String _compactNumber(int value) {
  if (value >= 10000) {
    final number = value / 10000;
    return '${number.toStringAsFixed(number >= 100 ? 0 : 1)}万字';
  }
  return '$value字';
}

/// Returns elapsed whole days for the owner's stored creation time.
///
/// [DateTime.tryParse] retains an explicit offset when the API provides one;
/// values without an offset are interpreted in the device's local timezone.
/// Invalid and future dates are omitted rather than inventing a one-day value.
int? _daysSince(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  final normalized = value.contains('T')
      ? value
      : value.replaceFirst(RegExp(r'\s+'), 'T');
  final created = DateTime.tryParse(normalized);
  if (created == null) return null;
  final days = DateTime.now().difference(created).inDays;
  return days < 0 ? null : days;
}

String _money(num value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
