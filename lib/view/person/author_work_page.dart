import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_editor_page.dart';
import 'package:book/view/person/author_page_components.dart';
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
  PlatformAuthorWork? work;
  bool busy = false;
  String? error;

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
      final result = await api.authorWork(owner, bookId);
      if (isCurrent) setState(() => work = result);
    } on PlatformApiException catch (e) {
      if (isCurrent) {
        setState(() {
          error = e.toString();
          if (e.unauthorized || e.code == 403 || e.code == 404) work = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget buildBody(List<Widget> children) => !isCurrent
      ? accountChanged()
      : RefreshIndicator(
          onRefresh: load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              if (busy) const LinearProgressIndicator(),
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
              ...children,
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

  Future<void> _edit(PlatformAuthorBook book) async {
    if (busy || !checkOwner()) return;
    final result = await Navigator.of(context).push<PlatformAuthorBook>(
      MaterialPageRoute(
        builder: (_) => AuthorBookEditorPage(
          api: api,
          account: owner,
          categories: widget.categories,
          book: book,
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
        builder: (_) =>
            AuthorChaptersPage(api: api, account: owner, bookId: bookId),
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
                                AuthorStatus(book.signed ? '已签约' : '未签约'),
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
        ]),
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
  @override
  PlatformApi get api => widget.api;
  @override
  PlatformAccount get owner => widget.account;
  @override
  int get bookId => widget.bookId;

  bool _selecting = false;
  final Set<int> _selected = {};

  @override
  Future<void> load() async {
    await super.load();
    if (!mounted) return;
    final ids = work?.chapters.map((chapter) => chapter.id).toSet() ?? <int>{};
    setState(() {
      _selected.retainAll(ids);
      if (ids.isEmpty || !isCurrent) _selecting = false;
    });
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
        builder: (_) => AuthorChapterEditorPage(
          api: api,
          account: owner,
          book: book,
          chapterId: chapter?.id,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null && isCurrent) {
      authorMessage(context, '章节已保存：${result.statusLabel}');
    }
    await load();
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
            if (isCurrent && detail != null && detail.chapters.isNotEmpty)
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
          child: buildBody([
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
              const SizedBox(height: 12),
              if (detail.chapters.isEmpty)
                const AuthorNotice(
                  icon: Icons.edit_note_outlined,
                  message: '尚无章节，点击新增章节开始创作。',
                )
              else
                for (final chapter in detail.chapters) ...[
                  AuthorPanel(
                    padding: EdgeInsets.zero,
                    child: _chapterTile(p, chapter),
                  ),
                  const SizedBox(height: 6),
                ],
            ],
          ]),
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

  Widget _chapterTile(AppPalette p, PlatformAuthorChapter chapter) => ListTile(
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
