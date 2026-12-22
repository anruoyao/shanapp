import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:flutter/material.dart';
import 'package:remixicon/remixicon.dart';

/// Independent author-app landing canvas for the writer's works.
///
/// The work actions intentionally live in one bottom capsule rather than a
/// narrow rail. This keeps the selected work as the visual focus and leaves
/// the page comfortable on compact screens and with larger text settings.
class StudioWorksTab extends StatefulWidget {
  const StudioWorksTab({
    super.key,
    required this.books,
    required this.selectedBook,
    required this.accountCreatedAt,
    required this.busy,
    required this.onRefresh,
    required this.onSelect,
    required this.onCreate,
    required this.onOpenCalendar,
    required this.onOpenWork,
    required this.onOpenChapters,
    required this.onWrite,
    required this.onOpenContract,
    required this.onOpenSettings,
  });

  final List<PlatformAuthorBook> books;
  final PlatformAuthorBook? selectedBook;
  final String? accountCreatedAt;
  final bool busy;
  final Future<void> Function() onRefresh;
  final ValueChanged<PlatformAuthorBook> onSelect;
  final VoidCallback onCreate;
  final VoidCallback onOpenCalendar;
  final ValueChanged<PlatformAuthorBook> onOpenWork;
  final ValueChanged<PlatformAuthorBook> onOpenChapters;
  final ValueChanged<PlatformAuthorBook> onWrite;
  final ValueChanged<PlatformAuthorBook> onOpenContract;
  final ValueChanged<PlatformAuthorBook> onOpenSettings;

  @override
  State<StudioWorksTab> createState() => _StudioWorksTabState();
}

class _StudioWorksTabState extends State<StudioWorksTab> {
  late final PageController _pageController;
  int _pageIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageIndex = _indexFor(widget.selectedBook, widget.books);
    _pageController = PageController(
      initialPage: _pageIndex,
      viewportFraction: .9,
    );
  }

  @override
  void didUpdateWidget(covariant StudioWorksTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIndex = _indexFor(widget.selectedBook, widget.books);
    if (nextIndex == _pageIndex || widget.books.isEmpty) return;
    _pageIndex = nextIndex;
    if (_pageController.hasClients) {
      _pageController.jumpToPage(nextIndex);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) {
          _pageController.jumpToPage(nextIndex);
        }
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  int _indexFor(PlatformAuthorBook? book, List<PlatformAuthorBook> books) {
    if (books.isEmpty || book == null) return 0;
    final index = books.indexWhere((item) => item.id == book.id);
    return index < 0 ? 0 : index;
  }

  void _pageChanged(int index) {
    if (index < 0 || index >= widget.books.length) return;
    setState(() => _pageIndex = index);
    if (widget.selectedBook?.id != widget.books[index].id) {
      widget.onSelect(widget.books[index]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    final pageIndex = widget.books.isEmpty
        ? 0
        : _pageIndex < 0
        ? 0
        : _pageIndex >= widget.books.length
        ? widget.books.length - 1
        : _pageIndex;
    final book = widget.books.isEmpty ? null : widget.books[pageIndex];
    return RefreshIndicator.adaptive(
      onRefresh: widget.onRefresh,
      color: palette.accent,
      backgroundColor: palette.surface,
      semanticsLabel: '刷新作品',
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 18),
              child: _Greeting(createdAt: widget.accountCreatedAt),
            ),
            if (book == null)
              _EmptyWorks(palette: palette, onCreate: widget.onCreate)
            else if (widget.books.length == 1)
              SizedBox(height: 410, child: _buildWorkCard(book, palette))
            else
              SizedBox(
                height: 410,
                child: PageView.builder(
                  // Do not paint a rectangular clipping plate around the
                  // carousel; only the cards themselves should be visible.
                  clipBehavior: Clip.none,
                  controller: _pageController,
                  itemCount: widget.books.length,
                  onPageChanged: _pageChanged,
                  physics: const BouncingScrollPhysics(),
                  itemBuilder: (context, index) => Padding(
                    // The gap belongs to the cards themselves; the viewport
                    // stays transparent and paints only the page background.
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 2,
                    ),
                    child: _buildWorkCard(widget.books[index], palette),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            _WorksActionCapsule(
              bookCount: widget.books.length,
              selectedIndex: _pageIndex,
              busy: widget.busy,
              palette: palette,
              onCreate: widget.onCreate,
              onOpenCalendar: widget.onOpenCalendar,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkCard(PlatformAuthorBook book, StudioPalette palette) =>
      _StudioWorkCard(
        book: book,
        busy: widget.busy,
        palette: palette,
        onOpenWork: () => widget.onOpenWork(book),
        onOpenChapters: () => widget.onOpenChapters(book),
        onWrite: () => widget.onWrite(book),
        onOpenContract: () => widget.onOpenContract(book),
        onOpenSettings: () => widget.onOpenSettings(book),
      );
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.createdAt});

  final String? createdAt;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? '上午好'
        : hour < 18
        ? '下午好'
        : '晚上好';
    final days = _tenureDays(createdAt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          greeting,
          style: TextStyle(
            color: palette.ink,
            fontFamily: 'QingLiu',
            fontSize: 32,
            height: 1.15,
          ),
        ),
        if (days != null) ...[
          const SizedBox(height: 4),
          Text(
            '今天是山海陪你的第 $days 天',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: palette.muted, fontSize: 15, height: 1.3),
          ),
        ],
      ],
    );
  }
}

int? _tenureDays(String? createdAt) {
  if (createdAt == null || createdAt.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(createdAt.trim().replaceFirst(' ', 'T'));
  if (parsed == null) return null;
  final startDate = parsed.toLocal();
  final now = DateTime.now();
  final start = DateTime(startDate.year, startDate.month, startDate.day);
  final today = DateTime(now.year, now.month, now.day);
  final days = today.difference(start).inDays + 1;
  return days > 0 ? days : null;
}

class _StudioWorkCard extends StatelessWidget {
  const _StudioWorkCard({
    required this.book,
    required this.busy,
    required this.palette,
    required this.onOpenWork,
    required this.onOpenChapters,
    required this.onWrite,
    required this.onOpenContract,
    required this.onOpenSettings,
  });

  final PlatformAuthorBook book;
  final bool busy;
  final StudioPalette palette;
  final VoidCallback onOpenWork;
  final VoidCallback onOpenChapters;
  final VoidCallback onWrite;
  final VoidCallback onOpenContract;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final cardShape = BorderRadius.circular(28);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            color: palette.isDark
                ? const Color(0xFF53627A)
                : palette.slateLight,
            borderRadius: cardShape,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: palette.isDark ? .24 : .13,
                ),
                blurRadius: 26,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .7),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .12),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: PicWidget(
                        book.cover,
                        width: 72,
                        height: 98,
                        radius: 9,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              button: true,
                              label: book.title,
                              hint: '打开作品管理',
                              onTap: busy ? null : onOpenWork,
                              child: InkWell(
                                onTap: busy ? null : onOpenWork,
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    book.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              book.statusLabel,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .82),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _BookMetadata(book: book),
                const SizedBox(height: 20),
                Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: .25),
                ),
                const SizedBox(height: 15),
                Text(
                  '最近更新：${_updateLabel(book.updateTime)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .86),
                    fontSize: 15,
                    height: 1.35,
                  ),
                ),
                const Spacer(),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final size = ((constraints.maxWidth - 16) / 3).clamp(
                      44.0,
                      48.0,
                    );
                    final gap = (constraints.maxWidth - size * 3).clamp(
                      0.0,
                      16.0,
                    );
                    return Row(
                      children: [
                        _ActionMenu(
                          size: size,
                          busy: busy,
                          palette: palette,
                          onOpenContract: onOpenContract,
                          onOpenSettings: onOpenSettings,
                        ),
                        SizedBox(width: gap / 2),
                        _RoundWorkAction(
                          tooltip: '章节管理',
                          size: size,
                          busy: busy,
                          palette: palette,
                          icon: RemixIcons.file_list_3_line,
                          onPressed: onOpenChapters,
                        ),
                        SizedBox(width: gap / 2),
                        _RoundWorkAction(
                          tooltip: '写章节',
                          size: size,
                          busy: busy,
                          palette: palette,
                          icon: RemixIcons.quill_pen_line,
                          accent: true,
                          onPressed: onWrite,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BookMetadata extends StatelessWidget {
  const _BookMetadata({required this.book});

  final PlatformAuthorBook book;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Colors.white.withValues(alpha: .94),
      fontSize: 14,
      height: 1.35,
    );
    return Wrap(
      spacing: 10,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('${book.wordCount}字', style: style),
        Text('|', style: style),
        Text('${book.chapterCount}章', style: style),
        Text('|', style: style),
        Text(book.completed ? '完本模式' : '连载模式', style: style),
      ],
    );
  }
}

String _updateLabel(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '暂无更新记录';
  final parsed = DateTime.tryParse(trimmed.replaceFirst(' ', 'T'));
  if (parsed == null) return trimmed;
  final date = parsed.toLocal();
  return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
}

class _ActionMenu extends StatelessWidget {
  const _ActionMenu({
    required this.size,
    required this.busy,
    required this.palette,
    required this.onOpenContract,
    required this.onOpenSettings,
  });

  final double size;
  final bool busy;
  final StudioPalette palette;
  final VoidCallback onOpenContract;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    alignmentOffset: const Offset(0, -8),
    style: MenuStyle(
      alignment: AlignmentDirectional.bottomStart,
      backgroundColor: WidgetStatePropertyAll(palette.surface),
      elevation: const WidgetStatePropertyAll(10),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    menuChildren: [
      MenuItemButton(
        onPressed: busy ? null : onOpenContract,
        leadingIcon: const Icon(RemixIcons.contract_line, size: 21),
        child: const Text('作品签约'),
      ),
      MenuItemButton(
        onPressed: busy ? null : onOpenSettings,
        leadingIcon: const Icon(RemixIcons.settings_5_line, size: 21),
        child: const Text('作品设置'),
      ),
    ],
    builder: (context, controller, child) => IconButton(
      tooltip: '作品操作',
      onPressed: busy
          ? null
          : () => controller.isOpen ? controller.close() : controller.open(),
      style: IconButton.styleFrom(
        minimumSize: Size(size, size),
        fixedSize: Size(size, size),
        padding: EdgeInsets.zero,
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: .15),
        shape: const CircleBorder(),
      ),
      icon: const Icon(Icons.menu, size: 23),
    ),
  );
}

class _RoundWorkAction extends StatelessWidget {
  const _RoundWorkAction({
    required this.tooltip,
    required this.size,
    required this.busy,
    required this.palette,
    required this.icon,
    required this.onPressed,
    this.accent = false,
  });

  final String tooltip;
  final double size;
  final bool busy;
  final StudioPalette palette;
  final IconData icon;
  final VoidCallback onPressed;
  final bool accent;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: busy ? null : onPressed,
    style: IconButton.styleFrom(
      minimumSize: Size(size, size),
      fixedSize: Size(size, size),
      padding: EdgeInsets.zero,
      foregroundColor: Colors.white,
      backgroundColor: accent
          ? palette.accent
          : Colors.white.withValues(alpha: .15),
      shape: const CircleBorder(),
    ),
    icon: Icon(icon, size: accent ? 24 : 22),
  );
}

class _WorksActionCapsule extends StatelessWidget {
  const _WorksActionCapsule({
    required this.bookCount,
    required this.selectedIndex,
    required this.busy,
    required this.palette,
    required this.onCreate,
    required this.onOpenCalendar,
  });

  final int bookCount;
  final int selectedIndex;
  final bool busy;
  final StudioPalette palette;
  final VoidCallback onCreate;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(minHeight: 72, maxWidth: 420),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: palette.line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: palette.isDark ? .22 : .06),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _CapsuleAction(
              icon: Icons.add_rounded,
              label: '新建',
              tooltip: '创建作品',
              enabled: !busy,
              palette: palette,
              onPressed: onCreate,
            ),
            _CapsuleDivider(palette: palette),
            _CapsuleContext(
              bookCount: bookCount,
              selectedIndex: selectedIndex,
              palette: palette,
            ),
            _CapsuleDivider(palette: palette),
            _CapsuleAction(
              icon: Icons.calendar_today_outlined,
              label: '日历',
              tooltip: '打卡日历',
              enabled: !busy,
              palette: palette,
              onPressed: onOpenCalendar,
            ),
          ],
        ),
      ),
    );
  }
}

class _CapsuleContext extends StatelessWidget {
  const _CapsuleContext({
    required this.bookCount,
    required this.selectedIndex,
    required this.palette,
  });

  final int bookCount;
  final int selectedIndex;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    final multiple = bookCount > 1;
    return Semantics(
      label: multiple ? '第 ${selectedIndex + 1} 本作品，共 $bookCount 本' : '当前作品',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 92, maxWidth: 150),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                multiple ? '左右滑动切换' : '当前作品',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (multiple) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var index = 0; index < bookCount; index++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: index == selectedIndex ? 14 : 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: index == selectedIndex
                                ? palette.accent
                                : palette.muted.withValues(alpha: .55),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CapsuleAction extends StatelessWidget {
  const _CapsuleAction({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.enabled,
    required this.palette,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool enabled;
  final StudioPalette palette;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    hint: tooltip,
    onTap: enabled ? onPressed : null,
    excludeSemantics: true,
    child: IconButton(
      tooltip: tooltip,
      onPressed: enabled ? onPressed : null,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      constraints: const BoxConstraints(minWidth: 56, minHeight: 52),
      icon: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 21),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
      color: palette.secondary,
      splashRadius: 26,
    ),
  );
}

class _CapsuleDivider extends StatelessWidget {
  const _CapsuleDivider({required this.palette});

  final StudioPalette palette;

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 30,
    color: palette.line,
    margin: const EdgeInsets.symmetric(horizontal: 2),
  );
}

class _EmptyWorks extends StatelessWidget {
  const _EmptyWorks({required this.palette, required this.onCreate});

  final StudioPalette palette;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_stories_outlined, color: palette.muted, size: 38),
          const SizedBox(height: 10),
          Text(
            '还没有作品',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '先创建一本作品，开始你的创作记录。',
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.secondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded),
            label: const Text('创建作品'),
          ),
        ],
      ),
    ),
  );
}
