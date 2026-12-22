import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_assistant_pages.dart';
import 'package:book/view/person/author_editor_page.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:book/view/person/author_studio_dashboard.dart';
import 'package:book/view/person/author_studio_sheets.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:book/view/person/author_studio_works.dart';
import 'package:book/view/person/author_work_page.dart';
import 'package:book/view/person/login_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Independent author workspace. Its page shell and visual tokens are kept
/// separate from the reader's presentation and navigation chrome.
class AuthorCenterPage extends StatefulWidget {
  const AuthorCenterPage({super.key, this.api});

  final PlatformApi? api;

  @override
  State<AuthorCenterPage> createState() => _AuthorCenterPageState();
}

class _AuthorCenterPageState extends State<AuthorCenterPage>
    with SingleTickerProviderStateMixin {
  PlatformApi get _api => widget.api ?? PlatformApi.instance;

  late final TabController _tabs;
  PlatformAccount? _account;
  PlatformUser? _ownerUser;
  PlatformAuthorOverview? _overview;
  int? _selectedBookId;
  int _activeIndex = 0;
  bool _busy = false;
  bool _needsLogin = false;
  String? _error;

  PlatformAuthorBook? get _selectedBook {
    final books = _overview?.books ?? const <PlatformAuthorBook>[];
    if (books.isEmpty) return null;
    for (final book in books) {
      if (book.id == _selectedBookId) return book;
    }
    return books.first;
  }

  @override
  void initState() {
    super.initState();
    _account = PlatformSession.account;
    _ownerUser = PlatformSession.user;
    PlatformSession.changes.addListener(_sessionChanged);
    _tabs = TabController(length: 3, vsync: this)..addListener(_tabsChanged);
    _load();
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_sessionChanged);
    _tabs
      ..removeListener(_tabsChanged)
      ..dispose();
    super.dispose();
  }

  void _tabsChanged() {
    if (!mounted || _activeIndex == _tabs.index) return;
    setState(() => _activeIndex = _tabs.index);
  }

  void _sessionChanged() {
    if (!mounted) return;
    final current = PlatformSession.account;
    if (current != _account) {
      if (current == null) {
        setState(() {
          _account = null;
          _ownerUser = null;
          _overview = null;
          _selectedBookId = null;
          _needsLogin = true;
          _busy = false;
          _error = null;
        });
      } else if (_account == null) {
        _load();
      } else {
        setState(() {
          _ownerUser = null;
          _overview = null;
          _selectedBookId = null;
          _busy = false;
        });
      }
      return;
    }
    setState(() {});
  }

  Future<void> _load({PlatformAccount? expectedOwner}) async {
    if (_busy) return;
    final account = PlatformSession.account;
    if ((expectedOwner != null && account != expectedOwner) ||
        (_account != null && _account != account)) {
      return;
    }
    final currentUser = PlatformSession.user;
    final ownerUser = currentUser?.ucode == account?.id ? currentUser : null;
    if (!mounted) return;
    setState(() {
      _account = account;
      _ownerUser = ownerUser;
      _overview = account == null ? null : _overview;
      _needsLogin = account == null;
      _error = null;
      _busy = account != null;
    });
    if (account == null) return;

    try {
      final result = await _api.authorOverview(account);
      if (mounted && account == PlatformSession.account) {
        final stillExists = result.books.any(
          (book) => book.id == _selectedBookId,
        );
        setState(() {
          _account = account;
          _overview = result;
          _selectedBookId = stillExists
              ? _selectedBookId
              : result.books.firstOrNull?.id;
          _needsLogin = false;
        });
      }
    } on PlatformApiException catch (error) {
      if (mounted && account == PlatformSession.account) {
        setState(() {
          _error = error.toString();
          _needsLogin = error.unauthorized;
          if (_needsLogin) _overview = null;
        });
      }
    } on Object catch (error) {
      if (mounted && account == PlatformSession.account) {
        setState(() => _error = '作者数据加载失败：$error');
      }
    } finally {
      if (mounted && account == PlatformSession.account) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _login() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );
    if (mounted) await _load();
  }

  bool _ensureCurrentAccount() {
    final account = _account;
    if (account != null && account == PlatformSession.account) return true;
    if (mounted) {
      setState(() {
        _ownerUser = null;
        _overview = null;
        _selectedBookId = null;
        _busy = false;
      });
    }
    return false;
  }

  Future<void> _create() async {
    final account = _account;
    final overview = _overview;
    if (_busy || account == null || overview == null) return;
    if (!_ensureCurrentAccount()) {
      await _load();
      return;
    }
    final result = await Navigator.of(context).push<PlatformAuthorBook>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorBookEditorPage(
            api: _api,
            account: account,
            categories: overview.categories,
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (account != PlatformSession.account) return;
    if (result != null) {
      authorMessage(context, '作品创建成功');
      setState(() => _selectedBookId = result.id);
    }
    await _load(expectedOwner: account);
  }

  Future<void> _openWork(PlatformAuthorBook book) async {
    final account = _account;
    final overview = _overview;
    if (_busy || account == null || overview == null) return;
    if (!_ensureCurrentAccount()) {
      await _load();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorWorkPage(
            api: _api,
            account: account,
            bookId: book.id,
            categories: overview.categories,
          ),
        ),
      ),
    );
    if (mounted && account == PlatformSession.account) {
      await _load(expectedOwner: account);
    }
  }

  Future<void> _openChapters(PlatformAuthorBook book) async {
    final account = _account;
    if (_busy || account == null || !_ensureCurrentAccount()) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorChaptersPage(
            api: _api,
            account: account,
            bookId: book.id,
          ),
        ),
      ),
    );
    if (mounted && account == PlatformSession.account) {
      await _load(expectedOwner: account);
    }
  }

  Future<void> _writeChapter(PlatformAuthorBook book) async {
    final account = _account;
    if (_busy || account == null || !_ensureCurrentAccount()) return;
    final result = await Navigator.of(context).push<PlatformAuthorChapter>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorChapterEditorPage(
            api: _api,
            account: account,
            book: book,
          ),
        ),
      ),
    );
    if (!mounted || account != PlatformSession.account) return;
    if (result != null) authorMessage(context, '章节已提交：${result.statusLabel}');
    await _load(expectedOwner: account);
  }

  Future<void> _openCalendar() async {
    final account = _account;
    if (account == null || !_ensureCurrentAccount()) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorCalendarPage(api: _api, account: account),
        ),
      ),
    );
  }

  Future<void> _openMetrics(PlatformAuthorBook book) async {
    final account = _account;
    if (account == null || !_ensureCurrentAccount()) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorMetricsPage(api: _api, account: account, book: book),
        ),
      ),
    );
  }

  Future<void> _openEarnings(
    PlatformAuthorBook book, {
    required AuthorEarningsMode mode,
  }) async {
    final account = _account;
    if (account == null || !_ensureCurrentAccount()) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorStudioTheme(
          child: AuthorEarningsPage(
            api: _api,
            account: account,
            book: book,
            month: _currentMonth(),
            mode: mode,
          ),
        ),
      ),
    );
  }

  Future<void> _openSettings(PlatformAuthorBook book) async {
    final account = _account;
    final overview = _overview;
    if (account == null || overview == null || !_ensureCurrentAccount()) return;
    final action = await showStudioWorkSettingsSheet(
      context,
      owner: account,
      book: book,
      categories: overview.categories,
    );
    if (!mounted || account != PlatformSession.account) return;
    switch (action) {
      case StudioWorkSettingsAction.edit:
        await Navigator.of(context).push<PlatformAuthorBook>(
          MaterialPageRoute(
            builder: (_) => AuthorStudioTheme(
              child: AuthorBookEditorPage(
                api: _api,
                account: account,
                categories: overview.categories,
                book: book,
              ),
            ),
          ),
        );
        if (mounted && account == PlatformSession.account) {
          await _load(expectedOwner: account);
        }
      case StudioWorkSettingsAction.delete:
        await _deleteWork(book);
      case null:
        return;
    }
  }

  Future<void> _openContract(PlatformAuthorBook book) async {
    final account = _account;
    if (account == null || !_ensureCurrentAccount()) return;
    await showStudioContractSheet(context, owner: account, book: book);
  }

  void _selectBook(PlatformAuthorBook book) {
    if (!_ensureCurrentAccount()) return;
    setState(() => _selectedBookId = book.id);
  }

  void _selectTab(int index) {
    if (_busy || _tabs.index == index) return;
    _tabs.animateTo(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOutCubic,
    );
  }

  void _leave() {
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  Future<void> _deleteWork(PlatformAuthorBook book) async {
    final account = _account;
    if (_busy || account == null || account != PlatformSession.account) return;
    final confirmed = await confirmAuthorAction(
      context,
      title: '删除作品',
      message: '确定删除《${book.title}》？作品及章节将无法恢复。',
      action: '确认删除',
    );
    if (!confirmed || !mounted || account != PlatformSession.account) return;
    setState(() => _busy = true);
    try {
      await _api.deleteAuthorBook(account, book.id);
      if (mounted && account == PlatformSession.account) {
        authorMessage(context, '作品已删除');
        setState(() => _busy = false);
        await _load(expectedOwner: account);
      }
    } on Object catch (error) {
      if (mounted && account == PlatformSession.account) {
        authorMessage(context, '删除作品失败：$error');
        setState(() => _busy = false);
      }
    }
  }

  static String _currentMonth() {
    final china = DateTime.now().toUtc().add(const Duration(hours: 8));
    return '${china.year.toString().padLeft(4, '0')}-${china.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return AuthorStudioTheme(
      child: Builder(
        builder: (studioContext) {
          final palette = StudioPalette.of(studioContext);
          final current = PlatformSession.account;
          final accountChanged = _account != null && current != _account;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: palette.isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: PopScope(
              canPop: true,
              child: Scaffold(
                backgroundColor: palette.background,
                appBar: AppBar(
                  backgroundColor: palette.surface,
                  surfaceTintColor: Colors.transparent,
                  leading: IconButton(
                    tooltip: '返回读者端',
                    onPressed: _busy ? null : _leave,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  title: const Text('作家助手'),
                ),
                bottomNavigationBar:
                    !_needsLogin && !accountChanged && _overview != null
                    ? _StudioBottomBar(
                        index: _activeIndex,
                        enabled: !_busy,
                        onSelected: _selectTab,
                      )
                    : null,
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (accountChanged)
                      _AccountChanged(onReturn: _leave)
                    else if (_needsLogin)
                      _LoginBody(busy: _busy, message: _error, onLogin: _login)
                    else if (_overview == null && !_busy)
                      _ErrorBody(message: _error, onRetry: _load)
                    else if (_overview == null)
                      Center(
                        child: CircularProgressIndicator(
                          color: palette.accent,
                          strokeWidth: 2,
                        ),
                      )
                    else
                      TabBarView(
                        controller: _tabs,
                        children: [
                          StudioWorksTab(
                            books: _overview!.books,
                            selectedBook: _selectedBook,
                            accountCreatedAt: _ownerUser?.createdAt,
                            busy: _busy,
                            onRefresh: _load,
                            onSelect: _selectBook,
                            onCreate: _create,
                            onOpenCalendar: _openCalendar,
                            onOpenWork: _openWork,
                            onOpenChapters: _openChapters,
                            onWrite: _writeChapter,
                            onOpenContract: _openContract,
                            onOpenSettings: _openSettings,
                          ),
                          StudioDataTab(
                            books: _overview!.books,
                            selectedBook: _selectedBook,
                            onSelect: _selectBook,
                            onOpenMetrics: _openMetrics,
                            onOpenDailyEarnings: (book) => _openEarnings(
                              book,
                              mode: AuthorEarningsMode.daily,
                            ),
                            onOpenMonthlyEarnings: (book) => _openEarnings(
                              book,
                              mode: AuthorEarningsMode.monthly,
                            ),
                          ),
                          StudioMineTab(
                            api: _api,
                            account: _account!,
                            user: _ownerUser,
                            overview: _overview!,
                            selectedBook: _selectedBook,
                            active: _activeIndex == 2,
                            onSelect: _selectBook,
                            onOpenWork: _openWork,
                            onOpenWorks: () => _selectTab(0),
                            onCreate: _create,
                            onOpenCalendar: _openCalendar,
                            onOpenData: () => _selectTab(1),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StudioBottomBar extends StatelessWidget {
  const _StudioBottomBar({
    required this.index,
    required this.enabled,
    required this.onSelected,
  });

  final int index;
  final bool enabled;
  final ValueChanged<int> onSelected;

  static const _items = <(IconData, IconData, String)>[
    (CupertinoIcons.book, CupertinoIcons.book_fill, '作品'),
    (CupertinoIcons.chart_bar, CupertinoIcons.chart_bar_alt_fill, '数据'),
    (CupertinoIcons.person, CupertinoIcons.person_fill, '我的'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(
          children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: _Destination(
                  icon: _items[i].$1,
                  selectedIcon: _items[i].$2,
                  label: _items[i].$3,
                  selected: index == i,
                  enabled: enabled,
                  onTap: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.zero,
        child: SizedBox(
          height: 60,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  selected ? selectedIcon : icon,
                  color: selected ? palette.accent : palette.secondary,
                  size: 22,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  color: selected ? palette.ink : palette.secondary,
                  fontSize: 11,
                  height: 1.1,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginBody extends StatelessWidget {
  const _LoginBody({
    required this.busy,
    required this.message,
    required this.onLogin,
  });

  final bool busy;
  final String? message;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                color: palette.softAccent,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Icon(
                Icons.edit_note_rounded,
                size: 36,
                color: palette.slateDark,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '创作，从这里继续',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message ?? '登录后管理作品、更新章节与查看创作数据。',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.secondary, height: 1.5),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: busy ? null : onLogin,
              child: const Text('登录后继续'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({this.message, required this.onRetry});

  final String? message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sync_problem_outlined, size: 36, color: palette.muted),
            const SizedBox(height: 14),
            Text(message ?? '作品暂时无法加载', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重新加载'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountChanged extends StatelessWidget {
  const _AccountChanged({required this.onReturn});

  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline_rounded, size: 34, color: palette.muted),
            const SizedBox(height: 12),
            Text(
              '登录账号已变更',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              '请返回读者端后，重新打开作者工作室。',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.secondary),
            ),
            const SizedBox(height: 14),
            TextButton(onPressed: onReturn, child: const Text('返回读者端')),
          ],
        ),
      ),
    );
  }
}
