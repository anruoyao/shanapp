import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_editor_page.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:flutter/material.dart';

class AuthorWorkPage extends StatefulWidget {
  const AuthorWorkPage({
    super.key,
    required this.api,
    required this.account,
    required this.bookId,
    required this.categories,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final int bookId;
  final List<PlatformAuthorCategory> categories;

  @override
  State<AuthorWorkPage> createState() => _AuthorWorkPageState();
}

abstract class _WorkState<T extends StatefulWidget>
    extends AuthorOwnedState<T> {
  PlatformApi get api;
  int get bookId;
  Future<PlatformAuthorWork> fetchWork();
  PlatformAuthorWork? work;
  bool busy = false;
  String? error;

  void applyWork(PlatformAuthorWork? result) => work = result;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy || !checkOwner()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await fetchWork();
      if (isCurrent) setState(() => applyWork(result));
    } on PlatformApiException catch (e) {
      if (isCurrent) {
        setState(() {
          error = e.toString();
          if (e.unauthorized || e.code == 403 || e.code == 404) {
            applyWork(null);
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget buildBody(
    List<Widget> children, {
    required Widget skeleton,
    List<Widget> slivers = const [],
  }) => !isCurrent
      ? accountChanged()
      : RefreshIndicator(
          onRefresh: load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(12),
                sliver: SliverList.list(
                  children: [
                    if (work == null && busy && error == null)
                      skeleton
                    else ...[
                      if (error != null) ...[
                        AuthorNotice(
                          icon: Icons.sync_problem_outlined,
                          message: error!,
                          action: OutlinedButton(
                            onPressed: busy ? null : load,
                            child: const Text('重新加载'),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (work != null) ...children,
                    ],
                  ],
                ),
              ),
              if (work != null) ...slivers,
            ],
          ),
        );
}

class _AuthorWorkPageState extends _WorkState<AuthorWorkPage> {
  @override
  PlatformApi get api => widget.api;
  @override
  PlatformAccount get owner => widget.account;
  @override
  int get bookId => widget.bookId;

  @override
  Future<PlatformAuthorWork> fetchWork() =>
      api.authorWork(owner, bookId, includeChapters: false);

  Future<void> _edit(PlatformAuthorBook book) async {
    if (busy || !checkOwner()) return;
    final result = await Navigator.of(context).push<PlatformAuthorBook>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorBookEditorPage(
            api: api,
            account: owner,
            categories: widget.categories,
            book: book,
          ),
        ),
      ),
    );
    if (!mounted || !isCurrent) {
      checkOwner();
      return;
    }
    if (result != null) authorMessage(context, '作品信息已保存');
    await load();
  }

  Future<void> _chapters() async {
    if (busy || !checkOwner()) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorChaptersPage(api: api, account: owner, bookId: bookId),
        ),
      ),
    );
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final book = work?.book;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(backgroundColor: p.sheet, title: const Text('作品管理')),
      body: SafeArea(
        child: buildBody([
          if (book != null) ...[
            AuthorPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PicWidget(
                        book.cover,
                        height: 100,
                        width: 74,
                        radius: AppDimens.coverRadius,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            if (book.author.isNotEmpty)
                              Text(
                                book.author,
                                style: TextStyle(color: p.inkSecondary),
                              ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                AuthorStatus(
                                  book.statusLabel,
                                  highlight: book.status == 1,
                                ),
                                AuthorStatus(book.contractStatusLabel),
                                AuthorStatus(book.completed ? '完结' : '连载'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (book.description.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      book.description,
                      style: TextStyle(color: p.inkSecondary, height: 1.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            AuthorPanel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.supervisor_account_outlined),
                    title: const Text('绑定编辑'),
                    subtitle: Text(
                      book.editorName.isEmpty ? '尚未绑定' : book.editorName,
                    ),
                  ),
                  Divider(height: 1, color: p.hairline),
                  ListTile(
                    leading: const Icon(Icons.menu_book_outlined),
                    title: const Text('章节管理'),
                    subtitle: Text(
                      '${book.chapterCount} 章 · ${book.wordCount} 字',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : _chapters,
                  ),
                  Divider(height: 1, color: p.hairline),
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('修改作品信息'),
                    subtitle: book.canEdit
                        ? (book.status == 0 ? const Text('修改后重新提交审核') : null)
                        : Text(book.editLockReason),
                    trailing: Icon(
                      book.canEdit ? Icons.chevron_right : Icons.lock_outline,
                    ),
                    onTap: busy || !book.canEdit ? null : () => _edit(book),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : _chapters,
              icon: const Icon(Icons.edit_note),
              label: const Text('进入章节管理'),
            ),
          ],
        ], skeleton: const _AuthorWorkSkeleton()),
      ),
    );
  }
}

class AuthorChaptersPage extends StatefulWidget {
  const AuthorChaptersPage({
    super.key,
    required this.api,
    required this.account,
    required this.bookId,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final int bookId;

  @override
  State<AuthorChaptersPage> createState() => _AuthorChaptersPageState();
}

class _AuthorChaptersPageState extends _WorkState<AuthorChaptersPage> {
  static const _chapterPageSize = 50;

  @override
  PlatformApi get api => widget.api;
  @override
  PlatformAccount get owner => widget.account;
  @override
  int get bookId => widget.bookId;

  final _chapters = <PlatformAuthorChapter>[];
  final _chapterIds = <int>{};
  int? _chapterBefore;
  int _chapterLoadGeneration = 0;
  bool _loadingMore = false;
  String? _loadMoreError;

  bool _selecting = false;
  final Set<int> _selected = {};

  @override
  Future<PlatformAuthorWork> fetchWork() =>
      api.authorWork(owner, bookId, chapterLimit: _chapterPageSize);

  @override
  void applyWork(PlatformAuthorWork? result) {
    super.applyWork(result);
    _chapters
      ..clear()
      ..addAll(result?.chapters ?? const []);
    _chapterIds
      ..clear()
      ..addAll(_chapters.map((chapter) => chapter.id));
    _chapterBefore = result?.chapterNextBefore;
    if (_chapterBefore != null && !_chapterIds.containsAll(_selected)) {
      // A refresh can unload selected rows. Exit batch mode rather than
      // changing which chapters a subsequent delete would affect.
      _selected.clear();
      _selecting = false;
    } else {
      _selected.retainAll(_chapterIds);
      if (_chapters.isEmpty) _selecting = false;
    }
  }

  @override
  Future<void> load() async {
    if (busy || !checkOwner()) return;
    // Refresh starts at the first page. An older load-more response must not
    // restore stale rows or replace the new cursor after a refresh or a save.
    _chapterLoadGeneration++;
    _loadingMore = false;
    _loadMoreError = null;
    await super.load();
  }

  Future<void> _loadMoreChapters() async {
    final before = _chapterBefore;
    if (before == null || busy || _loadingMore || !checkOwner()) return;
    final generation = _chapterLoadGeneration;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await api.authorWork(
        owner,
        bookId,
        chapterLimit: _chapterPageSize,
        chapterBefore: before,
      );
      if (!isCurrent || generation != _chapterLoadGeneration) return;
      final next = page.chapterNextBefore;
      if (next != null && next >= before) {
        throw PlatformApiException(-1, '章节分页返回异常');
      }
      setState(() {
        _chapters.addAll(
          page.chapters.where(
            (chapter) => chapter.id < before && _chapterIds.add(chapter.id),
          ),
        );
        _chapterBefore = next;
      });
    } on PlatformApiException catch (e) {
      if (isCurrent && generation == _chapterLoadGeneration) {
        setState(() {
          if (e.unauthorized || e.code == 403 || e.code == 404) {
            error = e.toString();
            applyWork(null);
          } else {
            _loadMoreError = e.toString();
          }
        });
      }
    } finally {
      if (mounted && generation == _chapterLoadGeneration) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _toggle(int id) {
    if (!_selected.contains(id) && _selected.length >= 100) {
      authorMessage(context, '最多选择100个章节，请分批删除');
      return;
    }
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _clearSelection() => setState(() {
    _selecting = false;
    _selected.clear();
  });

  Future<void> _edit([PlatformAuthorChapter? chapter]) async {
    final book = work?.book;
    if (busy || book == null || !checkOwner()) return;
    final result = await Navigator.of(context).push<PlatformAuthorChapter>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorChapterEditorPage(
            api: api,
            account: owner,
            book: book,
            chapterId: chapter?.id,
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (result != null && isCurrent) {
      authorMessage(context, '章节已保存：${result.statusLabel}');
      await load();
    }
  }

  Future<void> _delete(Set<int> ids) async {
    if (busy || ids.isEmpty || !checkOwner()) return;
    final confirmed = await confirmAuthorAction(
      context,
      title: '删除章节',
      message: '确定删除这 ${ids.length} 章？此操作不可撤销。',
      action: '删除',
    );
    if (!confirmed || busy || !checkOwner()) return;
    setState(() => busy = true);
    try {
      await api.deleteAuthorChapters(owner, bookId, ids);
      if (mounted && isCurrent) {
        _clearSelection();
        authorMessage(context, '章节已删除');
      }
    } on PlatformApiException catch (e) {
      if (mounted && isCurrent) authorMessage(context, e.toString());
    } finally {
      if (mounted) {
        setState(() => busy = false);
        await load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final detail = work;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: p.canvas,
        appBar: AppBar(
          backgroundColor: p.sheet,
          title: Text(_selecting ? '已选 ${_selected.length} 章' : '章节管理'),
          actions: [
            if (isCurrent && detail != null && _chapters.isNotEmpty)
              TextButton(
                onPressed: busy
                    ? null
                    : () => _selecting
                          ? _clearSelection()
                          : setState(() => _selecting = true),
                child: Text(_selecting ? '取消' : '批量删除'),
              ),
          ],
        ),
        body: SafeArea(
          child: buildBody(
            [
              if (detail != null) ...[
                AuthorPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        detail.book.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${detail.book.chapterCount} 章 · ${detail.book.wordCount} 字',
                        style: TextStyle(color: p.inkSecondary),
                      ),
                    ],
                  ),
                ),
                if (_chapters.isEmpty && _chapterBefore == null)
                  const AuthorNotice(
                    icon: Icons.edit_note_outlined,
                    message: '尚无章节，点击新增章节开始创作。',
                  ),
              ],
            ],
            skeleton: const _AuthorChaptersSkeleton(),
            slivers: _chapterSlivers(p),
          ),
        ),
        bottomNavigationBar: isCurrent && detail != null
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: _selecting
                      ? FilledButton.icon(
                          onPressed: busy || _selected.isEmpty
                              ? null
                              : () => _delete(Set.of(_selected)),
                          icon: const Icon(Icons.delete_outline),
                          label: Text('删除所选 (${_selected.length})'),
                        )
                      : FilledButton.icon(
                          onPressed: busy ? null : _edit,
                          icon: const Icon(Icons.add),
                          label: const Text('新增章节'),
                        ),
                ),
              )
            : null,
      ),
    );
  }

  List<Widget> _chapterSlivers(AppPalette p) => [
    SliverList.builder(
      itemCount: _chapters.length,
      itemBuilder: (_, index) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        child: AuthorPanel(
          padding: EdgeInsets.zero,
          child: _chapterTile(p, _chapters[index]),
        ),
      ),
    ),
    if (_chapterBefore != null)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              if (_loadMoreError != null)
                Text(_loadMoreError!, style: TextStyle(color: p.inkSecondary)),
              if (_loadingMore)
                const CircularProgressIndicator(semanticsLabel: '加载更多章节')
              else
                OutlinedButton(
                  onPressed: busy ? null : _loadMoreChapters,
                  child: Text(_loadMoreError == null ? '加载更多章节' : '重试加载更多章节'),
                ),
            ],
          ),
        ),
      ),
  ];

  Widget _chapterTile(AppPalette p, PlatformAuthorChapter chapter) => ListTile(
    key: ValueKey(chapter.id),
    enabled: !busy,
    leading: _selecting
        ? Checkbox(
            value: _selected.contains(chapter.id),
            onChanged: busy ? null : (_) => _toggle(chapter.id),
          )
        : null,
    title: Text(chapter.title.isEmpty ? '未命名章节' : chapter.title),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AuthorStatus(chapter.statusLabel, highlight: chapter.status == 1),
            Text('${chapter.words} 字', style: TextStyle(color: p.inkSecondary)),
          ],
        ),
        if (chapter.updateTime.isNotEmpty)
          Text(
            chapter.updateTime,
            style: TextStyle(fontSize: 12, color: p.inkTertiary),
          ),
      ],
    ),
    trailing: _selecting
        ? null
        : PopupMenuButton<String>(
            enabled: !busy,
            onSelected: (action) {
              if (action == 'edit') {
                _edit(chapter);
              } else {
                _delete({chapter.id});
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('编辑')),
              PopupMenuItem(value: 'delete', child: Text('删除')),
            ],
          ),
    onTap: busy
        ? null
        : () => _selecting ? _toggle(chapter.id) : _edit(chapter),
  );
}

class _AuthorWorkSkeleton extends StatelessWidget {
  const _AuthorWorkSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    child: Column(
      children: [
        _WorkSkeletonSurface(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SkeletonBox(width: 74, height: 100, radius: 12),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SkeletonBox(width: 154, height: 21, radius: 7),
                    const SizedBox(height: 12),
                    const SkeletonBox(width: 96, height: 12),
                    const SizedBox(height: 15),
                    const Row(
                      children: [
                        SkeletonBox(width: 58, height: 23, radius: 12),
                        SizedBox(width: 8),
                        SkeletonBox(width: 65, height: 23, radius: 12),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _WorkSkeletonSurface(
          child: Column(
            children: [
              const _SkeletonListRow(),
              Divider(height: 1, color: SkeletonBox.baseColor(context)),
              const _SkeletonListRow(),
              Divider(height: 1, color: SkeletonBox.baseColor(context)),
              const _SkeletonListRow(),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const SkeletonBox(height: 48, radius: 24),
      ],
    ),
  );
}

class _AuthorChaptersSkeleton extends StatelessWidget {
  const _AuthorChaptersSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    child: Column(
      children: [
        _WorkSkeletonSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SkeletonBox(width: 184, height: 19, radius: 7),
              const SizedBox(height: 12),
              Row(
                children: [
                  const SkeletonBox(width: 68, height: 13),
                  const SizedBox(width: 12),
                  SkeletonBox(width: 78, height: 13, radius: 7),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var index = 0; index < 6; index++) ...[
          _WorkSkeletonSurface(
            padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
            child: const Row(
              children: [
                SkeletonBox(width: 27, height: 27, radius: 14),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(height: 15, radius: 7),
                      SizedBox(height: 9),
                      SkeletonBox(width: 116, height: 11, radius: 6),
                    ],
                  ),
                ),
                SizedBox(width: 15),
                SkeletonBox(width: 16, height: 16, radius: 8),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 7),
        const SkeletonBox(height: 48, radius: 24),
      ],
    ),
  );
}

class _WorkSkeletonSurface extends StatelessWidget {
  const _WorkSkeletonSurface({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.line),
      ),
      child: child,
    );
  }
}

class _SkeletonListRow extends StatelessWidget {
  const _SkeletonListRow();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    child: Row(
      children: [
        SkeletonBox(width: 24, height: 24, radius: 12),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 126, height: 14, radius: 7),
              SizedBox(height: 8),
              SkeletonBox(width: 82, height: 11, radius: 6),
            ],
          ),
        ),
        SkeletonBox(width: 16, height: 16, radius: 8),
      ],
    ),
  );
}
