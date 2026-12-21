import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_editor_page.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:book/view/person/author_work_page.dart';
import 'package:book/view/person/login_page.dart';
import 'package:flutter/material.dart';

/// Native overview for all works owned by the logged-in platform account.
class AuthorCenterPage extends StatefulWidget {
  const AuthorCenterPage({super.key, this.api});

  final PlatformApi? api;

  @override
  State<AuthorCenterPage> createState() => _AuthorCenterPageState();
}

class _AuthorCenterPageState extends State<AuthorCenterPage> {
  PlatformApi get _api => widget.api ?? PlatformApi.instance;
  PlatformAccount? _account;
  PlatformAuthorOverview? _overview;
  bool _busy = false;
  bool _needsLogin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    final account = PlatformSession.account;
    setState(() {
      if (account != _account) _overview = null;
      _account = account;
      _needsLogin = account == null;
      _error = null;
      _busy = account != null;
    });
    if (account == null) return;
    try {
      final result = await _api.authorOverview(account);
      if (mounted && account == PlatformSession.account) {
        setState(() => _overview = result);
      }
    } on PlatformApiException catch (error) {
      if (mounted && account == PlatformSession.account) {
        setState(() {
          _error = error.toString();
          _needsLogin = error.unauthorized;
          if (_needsLogin) _overview = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (account != PlatformSession.account) await _load();
      }
    }
  }

  Future<void> _login() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );
    if (mounted) await _load();
  }

  Future<void> _openWork(PlatformAuthorBook book) async {
    final owner = _account;
    final overview = _overview;
    if (_busy || owner == null || overview == null) return;
    if (owner != PlatformSession.account) {
      await _load();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorWorkPage(
          api: _api,
          account: owner,
          bookId: book.id,
          categories: overview.categories,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _create() async {
    final owner = _account;
    final overview = _overview;
    if (_busy || owner == null || overview == null) return;
    if (owner != PlatformSession.account) {
      await _load();
      return;
    }
    final book = await Navigator.of(context).push<PlatformAuthorBook>(
      MaterialPageRoute(
        builder: (_) => AuthorBookEditorPage(
          api: _api,
          account: owner,
          categories: overview.categories,
        ),
      ),
    );
    if (!mounted) return;
    if (book != null && owner == PlatformSession.account) {
      authorMessage(context, '作品创建成功');
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final overview = _account == PlatformSession.account ? _overview : null;
    final needsLogin = _needsLogin || PlatformSession.account == null;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(backgroundColor: p.sheet, title: const Text('作者中心')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (needsLogin)
                AuthorNotice(
                  icon: Icons.edit_note_outlined,
                  message: _error ?? '登录后即可管理作品、撰写章节。',
                  action: FilledButton(
                    onPressed: _busy ? null : _login,
                    child: Text(_account == null ? '登录后继续' : '重新登录'),
                  ),
                )
              else if (overview == null && !_busy)
                AuthorNotice(
                  icon: Icons.sync_problem_outlined,
                  message: _error ?? '请重新加载作者中心。',
                  action: OutlinedButton(
                    onPressed: _load,
                    child: const Text('重新加载'),
                  ),
                )
              else if (overview != null) ...[
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _stats(p, overview),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '我的作品',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : _create,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('创建作品'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (overview.books.isEmpty)
                  const AuthorNotice(
                    icon: Icons.menu_book_outlined,
                    message: '还没有作品，开始写下你的第一本书吧。',
                  ),
                for (final book in overview.books) ...[
                  _workCard(p, book),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _stats(AppPalette p, PlatformAuthorOverview overview) => AuthorPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('创作概况', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        Row(
          children: [
            _stat(p, '作品数', overview.bookCount),
            _stat(p, '章节数', overview.chapterCount),
            _stat(p, '总字数', overview.wordCount),
          ],
        ),
      ],
    ),
  );

  Widget _stat(AppPalette p, String label, int count) => Expanded(
    child: Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: p.inkSecondary)),
      ],
    ),
  );

  Widget _workCard(AppPalette p, PlatformAuthorBook book) => AuthorPanel(
    padding: EdgeInsets.zero,
    child: ListTile(
      contentPadding: const EdgeInsets.all(12),
      leading: PicWidget(
        book.cover,
        height: 70,
        width: 52,
        radius: AppDimens.coverRadius,
      ),
      title: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              AuthorStatus(book.statusLabel, highlight: book.status == 1),
              AuthorStatus(book.completed ? '完结' : '连载'),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            '${book.chapterCount} 章 · ${book.wordCount} 字',
            style: TextStyle(color: p.inkSecondary),
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: _busy ? null : () => _openWork(book),
    ),
  );
}
