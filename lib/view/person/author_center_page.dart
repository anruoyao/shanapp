import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_assistant_pages.dart';
import 'package:book/view/person/author_editor_page.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:book/view/person/author_work_page.dart';
import 'package:book/view/person/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 独立的原生作者工作区。
///
/// The account is captured when the page opens. Every child request uses that
/// account explicitly and refuses to display data after the session changes.
class AuthorCenterPage extends StatefulWidget {
  const AuthorCenterPage({super.key, this.api});

  final PlatformApi? api;

  @override
  State<AuthorCenterPage> createState() => _AuthorCenterPageState();
}

class _AuthorCenterPageState extends State<AuthorCenterPage>
    with TickerProviderStateMixin {
  PlatformApi get _api => widget.api ?? PlatformApi.instance;

  late final AnimationController _introController;
  late final TabController _tabs;
  PlatformAccount? _account;
  PlatformAuthorOverview? _overview;
  bool _showIntro = true;
  bool _introFadingOut = false;
  bool _leaving = false;
  bool _busy = false;
  bool _needsLogin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _account = PlatformSession.account;
    PlatformSession.changes.addListener(_sessionChanged);
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
      reverseDuration: const Duration(milliseconds: 360),
    )..addStatusListener(_introStatus);
    _tabs = TabController(length: 3, vsync: this)..addListener(_tabsChanged);
    _introController.forward();
    _load();
  }

  void _introStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed) {
      if (_leaving) {
        Navigator.of(context).pop();
      } else if (_showIntro && !_introFadingOut) {
        setState(() => _introFadingOut = true);
        _introController.reverse();
      }
    } else if (status == AnimationStatus.dismissed &&
        _showIntro &&
        _introFadingOut &&
        !_leaving) {
      setState(() {
        _showIntro = false;
        _introFadingOut = false;
      });
    }
  }

  void _tabsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_sessionChanged);
    _introController
      ..removeStatusListener(_introStatus)
      ..dispose();
    _tabs
      ..removeListener(_tabsChanged)
      ..dispose();
    super.dispose();
  }

  void _sessionChanged() {
    if (!mounted) return;
    final current = PlatformSession.account;
    if (_account == null && current != null) {
      _load();
    } else if (current != _account) {
      setState(() => _busy = false);
    } else {
      setState(() {});
    }
  }

  Future<void> _load() async {
    if (_busy) return;
    final account = PlatformSession.account;
    if (!mounted) return;
    setState(() {
      _account = account;
      _overview = account == null ? null : _overview;
      _needsLogin = account == null;
      _error = null;
      _busy = account != null;
    });
    if (account == null) return;
    try {
      final result = await _api.authorOverview(account);
      if (mounted && account == PlatformSession.account) {
        setState(() {
          _account = account;
          _overview = result;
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

  Future<void> _create() async {
    final account = _account;
    final overview = _overview;
    if (_busy || account == null || overview == null) return;
    if (account != PlatformSession.account) {
      await _load();
      return;
    }
    final result = await Navigator.of(context).push<PlatformAuthorBook>(
      MaterialPageRoute(
        builder: (_) => AuthorBookEditorPage(
          api: _api,
          account: account,
          categories: overview.categories,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null && account == PlatformSession.account) {
      authorMessage(context, '作品创建成功');
    }
    await _load();
  }

  Future<void> _openWork(PlatformAuthorBook book) async {
    final account = _account;
    final overview = _overview;
    if (_busy || account == null || overview == null) return;
    if (account != PlatformSession.account) {
      await _load();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorWorkPage(
          api: _api,
          account: account,
          bookId: book.id,
          categories: overview.categories,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openCalendar() async {
    final account = _account;
    if (account == null || account != PlatformSession.account) {
      await _load();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorCalendarPage(api: _api, account: account),
      ),
    );
  }

  Future<void> _leave() async {
    if (_leaving || !mounted) return;
    setState(() {
      _leaving = true;
      _showIntro = true;
      _introFadingOut = false;
    });
    await _introController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final current = PlatformSession.account;
    final accountChanged = _account != null && current != _account;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: p.canvas,
        appBar: _showIntro
            ? null
            : AppBar(
                backgroundColor: p.sheet,
                title: const Text('作家助手'),
                leading: IconButton(
                  tooltip: '返回读者端',
                  onPressed: _busy || _leaving ? null : _leave,
                  icon: const Icon(Icons.arrow_back),
                ),
                actions: [
                  TextButton(
                    onPressed: _busy || _leaving ? null : _leave,
                    child: const Text('返回读者端'),
                  ),
                ],
              ),
        bottomNavigationBar:
            !_showIntro && !(_needsLogin || accountChanged) && _overview != null
            ? NavigationBar(
                height: 68,
                selectedIndex: _tabs.index,
                onDestinationSelected: (index) => _tabs.animateTo(index),
                backgroundColor: p.sheet,
                indicatorColor: p.accentSoft,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    label: '作品',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.insights_outlined),
                    label: '数据',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    label: '我的',
                  ),
                ],
              )
            : null,
        body: Stack(
          children: [
            SafeArea(
              child: accountChanged
                  ? _accountChanged()
                  : _needsLogin
                  ? _loginBody(p)
                  : _overview == null && !_busy
                  ? _errorBody()
                  : _overview == null
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        _WorksTab(
                          api: _api,
                          account: _account!,
                          overview: _overview!,
                          busy: _busy,
                          onRefresh: _load,
                          onCreate: _create,
                          onOpenWork: _openWork,
                          onOpenCalendar: _openCalendar,
                          onDelete: (book) async {
                            await _deleteWork(book);
                          },
                        ),
                        _DataTab(
                          api: _api,
                          account: _account!,
                          overview: _overview!,
                        ),
                        const _MineTab(),
                      ],
                    ),
            ),
            if (_showIntro) _LogoIntro(controller: _introController),
          ],
        ),
      ),
    );
  }

  Widget _loginBody(AppPalette p) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const SizedBox(height: 24),
      AuthorNotice(
        icon: Icons.edit_note_outlined,
        message: _error ?? '登录后即可管理作品、撰写章节。',
        action: FilledButton(
          onPressed: _busy ? null : _login,
          child: Text(_account == null ? '登录后继续' : '重新登录'),
        ),
      ),
      const SizedBox(height: 18),
      Text(
        '作家助手是独立的创作工作区，作品、数据与钱包信息只对当前平台账号可见。',
        textAlign: TextAlign.center,
        style: TextStyle(color: p.inkSecondary, height: 1.5),
      ),
    ],
  );

  Widget _errorBody() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      AuthorNotice(
        icon: Icons.sync_problem_outlined,
        message: _error ?? '请重新加载作者中心。',
        action: OutlinedButton(onPressed: _load, child: const Text('重新加载')),
      ),
    ],
  );

  Widget _accountChanged() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      AuthorNotice(
        icon: Icons.lock_outline,
        message: '登录账号已变更，请返回读者端后重新打开作者中心。',
        action: FilledButton(onPressed: _leave, child: const Text('返回读者端')),
      ),
    ],
  );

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
      }
      if (mounted) setState(() => _busy = false);
      await _load();
    } on PlatformApiException catch (error) {
      if (mounted && account == PlatformSession.account) {
        authorMessage(context, error.toString());
      }
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _LogoIntro extends StatelessWidget {
  const _LogoIntro({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = (size.width * .62).clamp(150.0, 280.0);
    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Center(
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: controller,
                curve: Curves.easeIn,
              ),
              child: ScaleTransition(
                scale: Tween<double>(begin: .86, end: 1).animate(
                  CurvedAnimation(
                    parent: controller,
                    curve: Curves.easeOutCubic,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'images/logo_shsm.png',
                      width: width,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      '作家助手',
                      style: TextStyle(
                        fontFamily: 'QingLiu',
                        fontSize: 26,
                        letterSpacing: 4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WorksTab extends StatelessWidget {
  const _WorksTab({
    required this.api,
    required this.account,
    required this.overview,
    required this.busy,
    required this.onRefresh,
    required this.onCreate,
    required this.onOpenWork,
    required this.onOpenCalendar,
    required this.onDelete,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformAuthorOverview overview;
  final bool busy;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onCreate;
  final Future<void> Function(PlatformAuthorBook book) onOpenWork;
  final Future<void> Function() onOpenCalendar;
  final Future<void> Function(PlatformAuthorBook book) onDelete;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _Greeting(
            palette: p,
            days: _daysWithPlatform(PlatformSession.user?.createdAt),
          ),
          const SizedBox(height: 12),
          AuthorPanel(
            child: Row(
              children: [
                _smallStat(p, '作品', overview.bookCount),
                _smallStat(p, '章节', overview.chapterCount),
                _smallStat(p, '字数', overview.wordCount),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  '我的作品',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : onOpenCalendar,
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('打卡日历'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: busy ? null : onCreate,
                icon: const Icon(Icons.add, size: 18),
                // Keep the shorter label used by the existing author route;
                // the tool list below also exposes the “新建作品” wording.
                label: const Text('创建作品'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (overview.books.isEmpty)
            _EmptyWorks(onCreate: onCreate)
          else
            SizedBox(
              height: 230,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: overview.books.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final book = overview.books[index];
                  return _WorkCard(
                    book: book,
                    palette: p,
                    busy: busy,
                    onOpen: () => onOpenWork(book),
                    onSettings: () => _showWorkActions(context, book),
                  );
                },
              ),
            ),
          const SizedBox(height: 16),
          Text('创作工具', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          AuthorPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.list_alt_outlined, color: p.accent),
                  title: const Text('作品列表'),
                  subtitle: const Text('管理作品信息、章节与签约'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: overview.books.isEmpty
                      ? onCreate
                      : () => onOpenWork(overview.books.first),
                ),
                Divider(height: 1, color: p.hairline),
                ListTile(
                  leading: Icon(Icons.edit_note_outlined, color: p.accent),
                  title: const Text('新建作品'),
                  subtitle: const Text('创建作品或继续写章节'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: overview.books.isEmpty
                      ? onCreate
                      : () => onOpenWork(overview.books.first),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _smallStat(AppPalette p, String label, int value) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: p.accent,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: p.inkSecondary)),
      ],
    ),
  );

  Future<void> _showWorkActions(
    BuildContext context,
    PlatformAuthorBook book,
  ) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppPalette.of(context).sheet,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('作品设置'),
              subtitle: const Text('封面、简介、标签与作品状态'),
              onTap: () => Navigator.of(sheetContext).pop('settings'),
            ),
            ListTile(
              leading: const Icon(Icons.handshake_outlined),
              title: const Text('作品签约'),
              subtitle: const Text('查看签约条件与审核说明'),
              onTap: () => Navigator.of(sheetContext).pop('contract'),
            ),
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('章节管理'),
              subtitle: Text('${book.chapterCount} 章 · ${book.wordCount} 字'),
              onTap: () => Navigator.of(sheetContext).pop('work'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'settings':
        await _showSettings(context, book);
      case 'contract':
        _showContract(context, book);
      case 'work':
        await onOpenWork(book);
    }
  }

  Future<void> _showSettings(
    BuildContext context,
    PlatformAuthorBook book,
  ) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppPalette.of(context).sheet,
      builder: (sheetContext) => _WorkSettingsSheet(
        api: api,
        account: account,
        book: book,
        categories: overview.categories,
        onDelete: () => Navigator.of(sheetContext).pop('delete'),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'delete') {
      await onDelete(book);
      return;
    }
    if (action == 'edit') {
      await Navigator.of(context).push<PlatformAuthorBook>(
        MaterialPageRoute(
          builder: (_) => AuthorBookEditorPage(
            api: api,
            account: account,
            categories: overview.categories,
            book: book,
          ),
        ),
      );
      if (context.mounted) await onRefresh();
    }
  }

  void _showContract(BuildContext context, PlatformAuthorBook book) {
    final qualified = book.chapterCount >= 20 && book.wordCount >= 50000;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('作品签约'),
        content: Text(
          qualified
              ? '《${book.title}》已达到基础签约条件：连续更新至少20章，累计字数达到5万字。申请详情请联系作品绑定编辑，最终签约仍需平台审核。'
              : '作品签约需要满足：连续更新至少20章，累计字数达到5万字。当前作品为 ${book.chapterCount} 章、${book.wordCount} 字，达到条件后可申请，提交后仍需平台审核。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.palette, required this.days});

  final AppPalette palette;
  final int days;

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? '上午好'
        : hour < 18
        ? '下午好'
        : '晚上好';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          greeting,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        const SizedBox(height: 5),
        Text('山海陪你的第 $days 天', style: TextStyle(color: palette.inkSecondary)),
      ],
    );
  }
}

int _daysWithPlatform(String? createdAt) {
  if (createdAt == null || createdAt.trim().isEmpty) return 1;
  final parsed = DateTime.tryParse(createdAt.replaceFirst(' ', 'T'));
  if (parsed == null) return 1;
  final local = parsed.toLocal();
  final today = DateTime.now();
  final start = DateTime(local.year, local.month, local.day);
  final current = DateTime(today.year, today.month, today.day);
  final days = current.difference(start).inDays + 1;
  return days < 1 ? 1 : days;
}

class _EmptyWorks extends StatelessWidget {
  const _EmptyWorks({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => AuthorPanel(
    child: Column(
      children: [
        const SizedBox(height: 12),
        Icon(
          Icons.menu_book_outlined,
          size: 44,
          color: AppPalette.of(context).inkTertiary,
        ),
        const SizedBox(height: 12),
        const Text('还没有作品，开始写下你的第一本书吧。'),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onCreate,
          icon: const Icon(Icons.add),
          label: const Text('创建第一部作品'),
        ),
        const SizedBox(height: 12),
      ],
    ),
  );
}

class _WorkCard extends StatelessWidget {
  const _WorkCard({
    required this.book,
    required this.palette,
    required this.busy,
    required this.onOpen,
    required this.onSettings,
  });

  final PlatformAuthorBook book;
  final AppPalette palette;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 274,
    child: AuthorPanel(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: busy ? null : onOpen,
        borderRadius: BorderRadius.circular(AppDimens.cardRadius),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PicWidget(
                    book.cover,
                    width: 66,
                    height: 88,
                    radius: AppDimens.coverRadius,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          children: [
                            AuthorStatus(
                              book.statusLabel,
                              highlight: book.status == 1,
                            ),
                            AuthorStatus(book.signed ? '已签约' : '未签约'),
                            if (book.appChannel == 1 || book.appChannel == 2)
                              AuthorStatus(book.appChannel == 1 ? '男频' : '女频'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '作品设置与签约',
                    onPressed: busy ? null : onSettings,
                    icon: const Icon(Icons.more_horiz),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                '${book.chapterCount} 章 · ${book.wordCount} 字',
                style: TextStyle(fontSize: 12, color: palette.inkSecondary),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Icon(
                    Icons.edit_note_outlined,
                    size: 16,
                    color: palette.accent,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '点击进入章节管理',
                    style: TextStyle(fontSize: 12, color: palette.accent),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WorkSettingsSheet extends StatelessWidget {
  const _WorkSettingsSheet({
    required this.api,
    required this.account,
    required this.book,
    required this.categories,
    required this.onDelete,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformAuthorBook book;
  final List<PlatformAuthorCategory> categories;
  final VoidCallback onDelete;

  Future<void> _sharePoster(BuildContext context) async {
    final posterKey = GlobalKey();
    final palette = AppPalette.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('作品海报'),
        content: RepaintBoundary(
          key: posterKey,
          child: Container(
            width: 250,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: palette.sheet,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: palette.hairline),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: PicWidget(
                    book.cover,
                    width: 108,
                    height: 144,
                    radius: AppDimens.coverRadius,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${book.wordCount} 字 · ${book.chapterCount} 章 · ${book.completed ? '完结' : '连载中'}',
                  style: TextStyle(color: palette.inkSecondary),
                ),
                const SizedBox(height: 14),
                Text(
                  book.description.isEmpty ? '山海书盟 · 与你共读' : book.description,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.inkSecondary, height: 1.5),
                ),
                const SizedBox(height: 14),
                Text(
                  '山海书盟 · 发现好故事',
                  style: TextStyle(color: palette.accent, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: () async {
              try {
                await WidgetsBinding.instance.endOfFrame;
                final renderObject = posterKey.currentContext
                    ?.findRenderObject();
                if (renderObject is! RenderRepaintBoundary) {
                  throw StateError('作品海报尚未完成渲染');
                }
                final image = await renderObject.toImage(pixelRatio: 3);
                try {
                  final data = await image.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  if (data == null) throw StateError('海报图片生成失败');
                  final directory = await getTemporaryDirectory();
                  final file = File(
                    '${directory.path}/shbook-work-${book.id}.png',
                  );
                  await file.writeAsBytes(
                    data.buffer.asUint8List(
                      data.offsetInBytes,
                      data.lengthInBytes,
                    ),
                    flush: true,
                  );
                  await SharePlus.instance.share(
                    ShareParams(
                      title: book.title,
                      text: '在山海书盟阅读《${book.title}》',
                      files: [XFile(file.path, mimeType: 'image/png')],
                    ),
                  );
                } finally {
                  image.dispose();
                }
              } catch (error) {
                if (dialogContext.mounted) {
                  authorMessage(dialogContext, '海报分享失败：$error');
                }
              }
            },
            icon: const Icon(Icons.share_outlined),
            label: const Text('分享'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final canEdit = book.canEdit;
    final lockReason = book.editLockReason;
    return FractionallySizedBox(
      heightFactor: .94,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
          children: [
            Text('作品设置', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PicWidget(
                  book.cover,
                  width: 94,
                  height: 126,
                  radius: AppDimens.coverRadius,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        children: [
                          AuthorStatus(
                            book.statusLabel,
                            highlight: book.status == 1,
                          ),
                          AuthorStatus(book.signed ? '已签约' : '未签约'),
                          AuthorStatus(book.completed ? '完结' : '连载'),
                          if (book.appChannel == 1 || book.appChannel == 2)
                            AuthorStatus(book.appChannel == 1 ? '男频' : '女频'),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${book.chapterCount} 章 · ${book.wordCount} 字',
                        style: TextStyle(color: p.inkSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _section(
              p,
              '作品简介',
              book.description.isEmpty ? '暂无简介' : book.description,
            ),
            const SizedBox(height: 14),
            _section(p, '标签', book.tags.isEmpty ? '暂无标签' : book.tags),
            const SizedBox(height: 18),
            if (lockReason.isNotEmpty)
              AuthorNotice(icon: Icons.lock_outline, message: lockReason)
            else
              FilledButton.icon(
                onPressed: canEdit
                    ? () => Navigator.of(context).pop('edit')
                    : null,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('修改作品信息'),
              ),
            const SizedBox(height: 18),
            Text('更多', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 5),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.share_outlined),
              title: const Text('分享海报'),
              subtitle: const Text('生成作品卡片并发送到其他应用'),
              onTap: () => _sharePoster(context),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.delete_outline, color: p.sectionAccent),
              title: Text('删除作品', style: TextStyle(color: p.sectionAccent)),
              subtitle: Text(
                book.canDelete ? '删除后无法恢复，请谨慎操作' : book.deleteLockReason,
                style: book.canDelete ? null : TextStyle(color: p.inkTertiary),
              ),
              onTap: book.canDelete ? onDelete : null,
            ),
            const SizedBox(height: 10),
            Text(
              '作品状态、封面、简介、标签及签约状态以平台审核结果为准。',
              style: TextStyle(fontSize: 12, color: p.inkTertiary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(AppPalette p, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 13, color: p.inkSecondary)),
      const SizedBox(height: 5),
      Text(value, style: TextStyle(color: p.ink, height: 1.5)),
    ],
  );
}

class _DataTab extends StatelessWidget {
  const _DataTab({
    required this.api,
    required this.account,
    required this.overview,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformAuthorOverview overview;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (overview.books.isEmpty) {
      return const Center(
        child: AuthorNotice(
          icon: Icons.insights_outlined,
          message: '创建作品后即可查看数据。',
        ),
      );
    }
    return PageView.builder(
      itemCount: overview.books.length,
      padEnds: true,
      itemBuilder: (context, index) {
        final book = overview.books[index];
        return Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 10, 24),
          child: AuthorPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PicWidget(
                      book.cover,
                      width: 58,
                      height: 76,
                      radius: AppDimens.coverRadius,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            book.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${book.chapterCount} 章 · ${book.wordCount} 字',
                            style: TextStyle(color: p.inkSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text('选择一项查看详细数据', style: TextStyle(color: p.inkSecondary)),
                const SizedBox(height: 8),
                _entry(
                  context,
                  icon: Icons.insights_outlined,
                  title: '每日数据',
                  subtitle: '读者、访客、评论与收藏趋势',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AuthorMetricsPage(
                        api: api,
                        account: account,
                        book: book,
                      ),
                    ),
                  ),
                ),
                _entry(
                  context,
                  icon: Icons.payments_outlined,
                  title: '每日收益预估',
                  subtitle: '按本月流水估算，正式金额以平台结算为准',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AuthorEarningsPage(
                        api: api,
                        account: account,
                        book: book,
                        month: _month(),
                        title: '每日收益预估',
                      ),
                    ),
                  ),
                ),
                _entry(
                  context,
                  icon: Icons.receipt_long_outlined,
                  title: '每月收益预估',
                  subtitle: '查看本月估算汇总与每日明细',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AuthorEarningsPage(
                        api: api,
                        account: account,
                        book: book,
                        month: _month(),
                      ),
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

  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final p = AppPalette.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: p.accent),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  String _month() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
  }
}

class _MineTab extends StatelessWidget {
  const _MineTab();

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final user = PlatformSession.user;
    final avatar = PlatformConfig.resolveMediaUrl(user?.avatar ?? '');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        AuthorPanel(
          child: Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundImage: avatar.isNotEmpty
                    ? NetworkImage(avatar)
                    : const AssetImage('images/fu.png'),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.displayName ?? '书友',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      user?.group.isNotEmpty == true ? user!.group : '平台作者',
                      style: TextStyle(color: p.inkSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AuthorPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('钱包', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 14),
              Row(
                children: [
                  _walletValue(p, '金币', user?.jinbi ?? 0),
                  _walletValue(p, '积分', user?.score ?? 0),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AuthorPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('关于作家助手', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 9),
              Text(
                '在这里管理作品、章节与创作数据。新建作品后可持续更新章节，达到签约条件后提交平台审核。',
                style: TextStyle(color: p.inkSecondary, height: 1.55),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '数据与钱包均来自当前平台账号，切换账号后请重新打开作者中心。',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: p.inkTertiary),
        ),
      ],
    );
  }

  Widget _walletValue(AppPalette p, String label, int value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: p.accent,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: p.inkSecondary)),
      ],
    ),
  );
}
