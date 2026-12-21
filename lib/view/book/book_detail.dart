import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_book_support.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_rewards.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/book_character_strip.dart';
import 'package:book/view/book/book_support_page.dart';
import 'package:book/view/book/subscription_flow.dart';
import 'package:book/view/person/profile_page.dart';
import 'package:book/widgets/pressable.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:readmore/readmore.dart';
import 'package:remixicon/remixicon.dart';

/// 书籍详情：先展示作品与编辑信息，底部保留阅读入口。
class BookDetail extends ConsumerStatefulWidget {
  final BookInfo _bookInfo;

  const BookDetail(this._bookInfo, {super.key, this.api});

  final PlatformApi? api;

  @override
  ConsumerState<BookDetail> createState() => _BookDetailState();
}

class _BookDetailState extends ConsumerState<BookDetail> {
  late Book book;
  late Future<bool> _readingProgress;
  PlatformAccount? _progressAccount;
  bool _openingReader = false;
  final _subscription = SubscriptionFlow();
  PlatformBookSupport? _updatedSupport;
  final _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  BookInfo get info => widget._bookInfo;

  @override
  void initState() {
    super.initState();
    book = info.toBook();
    _loadReadingProgress();
  }

  @override
  void didUpdateWidget(covariant BookDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    book = info.toBook();
    if (oldWidget._bookInfo.id != info.id || oldWidget.api != widget.api) {
      _updatedSupport = null;
      _loadReadingProgress();
    }
  }

  void _loadReadingProgress() {
    _progressAccount = PlatformSession.account;
    _readingProgress = PlatformReaderProgressStore.hasProgress(
      book.id,
      api: widget.api,
      books: _progressAccount == null
          ? ref.read(readerBookRepositoryProvider)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_progressAccount != PlatformSession.account) _loadReadingProgress();
    final support = _updatedSupport ?? info.support;
    final p = AppPalette.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.canvas,
        body: SafeArea(
          bottom: false,
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.only(bottom: 20),
            children: [
              _BookHero(
                info: info,
                palette: p,
                toolbar: _TopBar(
                  palette: p,
                  title: '主页',
                  bookTitle: _displayText(info.name, fallback: '书籍详情'),
                  onAccount: _openAccount,
                  transparent: true,
                ),
                actions: _ActionRow(
                  palette: p,
                  inShelf: ref.watch(shelfModelProvider).inShelf(info.id),
                  signed: info.signed,
                  onShelf: _toggleShelf,
                  onSubscribe: _subscribeBook,
                  onCatalog: _openChapters,
                ),
              ),
              if (info.editorName.trim().isNotEmpty ||
                  info.teamName.trim().isNotEmpty)
                _EditorialBinding(info: info, palette: p),
              _IntroSection(info: info, palette: p),
              _CatalogPreview(info: info, palette: p, onTap: _openChapters),
              BookCharacterStrip(characters: info.characters),
              if (support != null) ...[
                const SizedBox(height: 8),
                _EngagementSection(
                  palette: p,
                  support: support,
                  onSupport: _openSupport,
                ),
              ],
              const SizedBox(height: 8),
              _AuthorSection(info: info, palette: p),
              if (support != null && support.tipCoins != null) ...[
                const SizedBox(height: 8),
                _FansSection(palette: p, support: support),
              ],
              const SizedBox(height: 8),
              _RedPacketSection(palette: p, onTap: _comingSoon),
              const SizedBox(height: 8),
              _CommentSection(
                palette: p,
                controller: _commentController,
                onSubmit: _submitComment,
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
        bottomNavigationBar: FutureBuilder<bool>(
          future: _readingProgress,
          builder: (context, snapshot) => _BottomBar(
            palette: p,
            bottomInset: bottomInset,
            hasProgress: snapshot.connectionState == ConnectionState.done
                ? snapshot.data == true
                : PlatformReaderProgressStore.hasCachedProgress(
                    book.id,
                    book: book,
                  ),
            onListen: _comingSoon,
            onRead: _openRead,
          ),
        ),
      ),
    );
  }

  Future<void> _openSupport(PlatformTicket? ticket) async {
    final bookId = PlatformConfig.bookIdOf(info.id);
    if (bookId == null || bookId <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BookSupportPage(
          api: widget.api ?? PlatformApi.instance,
          bookId: bookId,
          title: info.name,
          ticket: ticket,
          onUpdated: (updated) {
            if (mounted && PlatformConfig.bookIdOf(info.id) == bookId) {
              setState(() => _updatedSupport = updated);
            }
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _toggleShelf() {
    ref.read(shelfModelProvider).modifyShelf(book);
  }

  Future<void> _subscribeBook() async {
    final bookId = PlatformConfig.bookIdOf(
      book.bookUrl.trim().isNotEmpty ? book.bookUrl : book.id,
    );
    if (bookId == null || bookId <= 0) return;
    if (!info.paidBook) {
      BotToast.showText(text: '本书免费阅读');
      return;
    }
    await _subscription.subscribeBook(
      context,
      widget.api ?? PlatformApi.instance,
      bookId,
    );
  }

  void _comingSoon() {
    BotToast.showText(text: '该功能暂未开放，敬请期待');
  }

  Future<void> _openAccount() async {
    if (PlatformSession.isLoggedIn) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const ProfilePage()));
    } else {
      await Routes.navigateTo(context, Routes.login);
    }
    if (mounted) setState(_loadReadingProgress);
  }

  void _submitComment() {
    final text = _commentController.text.trim();
    if (text.isEmpty) {
      BotToast.showText(text: '请输入书评');
      return;
    }
    if (text.characters.length > 360) {
      BotToast.showText(text: '书评不能超过360字');
      return;
    }
    BotToast.showText(text: '书评发布暂未开放');
  }

  Future<void> _openRead() async {
    if (_openingReader) return;
    _openingReader = true;
    try {
      await Routes.navigateTo(
        context,
        Routes.read,
        params: {'read': jsonEncode(book)},
      );
    } finally {
      _openingReader = false;
      if (mounted) setState(_loadReadingProgress);
    }
  }

  Future<void> _openChapters() async {
    await Routes.navigateTo(
      context,
      Routes.chapters,
      params: {'chapters': jsonEncode(info)},
    );
    if (mounted) setState(_loadReadingProgress);
  }

  String _displayText(String? s, {String fallback = ''}) {
    final value = (s ?? '').trim();
    if (value.isEmpty || value == 'null') return fallback;
    return value;
  }
}

// ---------------------------------------------------------------------------
// Platform entry (骨架屏加载)
// ---------------------------------------------------------------------------

/// 平台书籍详情入口：点击后立即进入页面，接口返回前展示骨架屏。
class PlatformBookDetailPage extends StatefulWidget {
  const PlatformBookDetailPage({super.key, required this.bookId, this.api});

  final int bookId;
  final PlatformApi? api;

  @override
  State<PlatformBookDetailPage> createState() => _PlatformBookDetailPageState();
}

class _PlatformBookDetailPageState extends State<PlatformBookDetailPage> {
  BookInfo? _info;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await (widget.api ?? PlatformApi.instance).book(
        widget.bookId,
      );
      if (!mounted) return;
      setState(() {
        _info = detail.toBookInfo();
        _loading = false;
      });
    } on PlatformApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '获取详情失败：$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info != null) return BookDetail(info, api: widget.api);

    final p = AppPalette.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopBar(
                palette: p,
                title: '主页',
                bookTitle: '书籍详情',
                onAccount: () => Routes.navigateTo(context, Routes.login),
              ),
              Expanded(
                child: _loading
                    ? _BookDetailSkeleton(palette: p)
                    : _DetailErrorView(
                        message: _error ?? '获取详情失败',
                        onRetry: _load,
                      ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _SkeletonBottomBar(
          palette: p,
          bottomInset: bottomInset,
        ),
      ),
    );
  }
}

class _DetailErrorView extends StatelessWidget {
  const _DetailErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: p.inkSecondary,
              ),
            ),
            const SizedBox(height: 14),
            TextButton(onPressed: onRetry, child: const Text('重新加载')),
          ],
        ),
      ),
    );
  }
}

/// 详情页骨架屏：封面 / 操作栏 / 简介 / 目录 / 作品信息。
class _BookDetailSkeleton extends StatelessWidget {
  const _BookDetailSkeleton({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return SkeletonShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          // 封面 + 标题信息
          Container(
            color: p.sheet,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(width: 84, height: 112, radius: 3),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      SkeletonBox(width: 180, height: 20),
                      SizedBox(height: 10),
                      SkeletonBox(width: 110, height: 12),
                      SizedBox(height: 8),
                      SkeletonBox(width: 80, height: 11),
                      SizedBox(height: 12),
                      SkeletonBox(width: 150, height: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 操作栏
          Container(
            color: p.sheet,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    const Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 4,
                        children: [
                          SkeletonBox(width: 16, height: 16, radius: 4),
                          SkeletonBox(width: 24, height: 10),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          // 简介
          Container(
            color: p.sheet,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                SkeletonBox(width: 70, height: 15),
                SizedBox(height: 12),
                SkeletonBox(height: 12),
                SizedBox(height: 9),
                SkeletonBox(height: 12),
                SizedBox(height: 9),
                SkeletonBox(width: 200, height: 12),
              ],
            ),
          ),
          // 目录
          Container(
            color: p.sheet,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    SkeletonBox(width: 40, height: 15),
                    Spacer(),
                    SkeletonBox(width: 50, height: 12),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: p.fill,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: const [
                      SkeletonBox(width: 18, height: 18, radius: 4),
                      SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 150, height: 13),
                            SizedBox(height: 5),
                            SkeletonBox(width: 90, height: 10),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 作品信息
          Container(
            color: p.sheet,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(width: 70, height: 15),
                const SizedBox(height: 10),
                for (var i = 0; i < 3; i++)
                  const SizedBox(
                    height: 38,
                    child: Row(
                      children: [
                        SkeletonBox(width: 40, height: 11),
                        SizedBox(width: 14),
                        SkeletonBox(width: 120, height: 12),
                      ],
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

class _SkeletonBottomBar extends StatelessWidget {
  const _SkeletonBottomBar({required this.palette, required this.bottomInset});

  final AppPalette palette;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return SkeletonShimmer(
      child: Container(
        padding: EdgeInsets.fromLTRB(6, 5, 6, 5 + bottomInset),
        decoration: BoxDecoration(
          color: p.sheet,
          border: Border(top: BorderSide(color: p.hairline, width: 0.5)),
        ),
        child: Row(
          children: const [
            Expanded(
              child: SizedBox(
                height: 44,
                child: Center(child: SkeletonBox(width: 56, height: 14)),
              ),
            ),
            Expanded(child: SkeletonBox(height: 44, radius: 22)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chrome
// ---------------------------------------------------------------------------

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.palette,
    required this.title,
    required this.bookTitle,
    required this.onAccount,
    this.transparent = false,
  });

  final AppPalette palette;
  final String title;
  final String bookTitle;
  final VoidCallback onAccount;
  final bool transparent;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      height: 44,
      color: transparent ? null : p.sheet,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Pressable(
            onTap: () => Navigator.of(context).maybePop(),
            haptic: false,
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  SizedBox(
                    width: 36,
                    child: Icon(
                      CupertinoIcons.chevron_back,
                      size: 20,
                      color: p.ink,
                    ),
                  ),
                  Text(title, style: TextStyle(fontSize: 16, color: p.ink)),
                ],
              ),
            ),
          ),
          const Spacer(),
          Pressable(
            onTap: onAccount,
            haptic: false,
            child: SizedBox(
              width: 36,
              height: 44,
              child: Center(
                child: PlatformSession.user?.avatar.isNotEmpty == true
                    ? ClipOval(
                        child: PicWidget(
                          PlatformSession.user!.avatar,
                          width: 24,
                          height: 24,
                        ),
                      )
                    : Icon(
                        RemixIcons.user_3_fill,
                        size: 22,
                        color: p.inkSecondary,
                      ),
              ),
            ),
          ),
          Pressable(
            onTap: () => Routes.navigateTo(
              context,
              Routes.search,
              params: {'type': 'book', 'name': ''},
            ),
            haptic: false,
            child: SizedBox(
              width: 40,
              height: 44,
              child: Icon(
                CupertinoIcons.search,
                size: 19,
                color: p.inkSecondary,
              ),
            ),
          ),
          Pressable(
            onTap: () => _showBookMenu(context),
            haptic: false,
            child: SizedBox(
              width: 40,
              height: 44,
              child: Icon(
                RemixIcons.menu_line,
                size: 20,
                color: p.inkSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showBookMenu(BuildContext context) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              Clipboard.setData(ClipboardData(text: bookTitle));
              BotToast.showText(text: '书名已复制');
            },
            child: const Text('复制书名'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              BotToast.showText(text: '举报功能暂未开放');
            },
            child: const Text('举报本书'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: const Text('取消'),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header info
// ---------------------------------------------------------------------------

const double _detailCoverWidth = 84;

class _BookHero extends StatelessWidget {
  const _BookHero({
    required this.info,
    required this.palette,
    required this.toolbar,
    required this.actions,
  });

  final BookInfo info;
  final AppPalette palette;
  final Widget toolbar;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final coverUrl = PicWidget.normalizeUrl(info.coverUrl);
    return ColoredBox(
      color: palette.sheet,
      child: ClipRect(
        child: Stack(
          children: [
            if (coverUrl.isNotEmpty) ...[
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) => ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Opacity(
                      opacity: 0.15,
                      child: OverflowBox(
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: PicWidget(
                          coverUrl,
                          width: constraints.maxWidth,
                          height: constraints.maxWidth * 1.75,
                          fit: BoxFit.fill,
                          // The blur can use the foreground cover's cached decode.
                          cacheWidth:
                              (_detailCoverWidth *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 21,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        palette.sheet.withValues(alpha: 0),
                        palette.sheet,
                      ],
                    ),
                  ),
                ),
              ),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                toolbar,
                _BookHeader(info: info, palette: palette),
                actions,
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BookHeader extends StatelessWidget {
  const _BookHeader({required this.info, required this.palette});

  final BookInfo info;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final category = info.category.trim();
    final author = info.author.trim();
    final stats =
        '${(info.words / 10000).toStringAsFixed(1)}万字 | '
        '${_formatCount(info.ratingCount)}点击 | '
        '${_formatCount(info.collectionCount)}收藏';
    final update = _shortDate(info.updatedAt);
    final tags = info.tags.isEmpty ? [category] : info.tags;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(boxShadow: p.coverShadow),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: PicWidget(
                    info.coverUrl,
                    width: _detailCoverWidth,
                    height: 112,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.name.trim().isEmpty ? '未知书名' : info.name.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [category, author].where((v) => v.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.inkSecondary),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      stats,
                      style: TextStyle(fontSize: 12, color: p.inkSecondary),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${info.paidBook ? 'VIP' : '免费'} | ${info.status.isEmpty ? '连载' : info.status} | 更新: ${update.isEmpty ? '—' : update}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.inkSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (tags.any((tag) => tag.trim().isNotEmpty)) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 5,
              runSpacing: 4,
              children: [
                for (final tag in tags.where((tag) => tag.trim().isNotEmpty))
                  _Tag(text: tag.trim(), palette: p),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.palette});

  final String text;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: palette.fill,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, color: palette.inkSecondary),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Action row
// ---------------------------------------------------------------------------

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.palette,
    required this.inShelf,
    required this.signed,
    required this.onShelf,
    required this.onSubscribe,
    required this.onCatalog,
  });

  final AppPalette palette;
  final bool inShelf;
  final bool signed;
  final VoidCallback onShelf;
  final VoidCallback onSubscribe;
  final VoidCallback onCatalog;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final selectedColor =
        Theme.of(context).bottomNavigationBarTheme.selectedItemColor ?? p.ink;
    final items = [
      _ActionCell(
        icon: inShelf ? CupertinoIcons.bookmark_fill : CupertinoIcons.bookmark,
        label: inShelf ? '已收藏' : '收藏',
        tint: inShelf ? selectedColor : p.ink,
        onTap: onShelf,
      ),
      _ActionCell(
        icon: RemixIcons.bookmark_2_line,
        label: '订阅',
        tint: p.ink,
        onTap: onSubscribe,
      ),
      _ActionCell(
        icon: RemixIcons.list_unordered,
        label: '目录',
        tint: p.ink,
        onTap: onCatalog,
      ),
      if (signed)
        _ActionCell(
          icon: RemixIcons.file_list_3_line,
          label: '签约作品',
          tint: p.inkSecondary,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: p.sheet.withValues(alpha: 0.7),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: p.cardBorder),
        ),
        child: Row(children: [for (final item in items) Expanded(child: item)]),
      ),
    );
  }
}

class _ActionCell extends StatelessWidget {
  const _ActionCell({
    required this.icon,
    required this.label,
    required this.tint,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 4,
          children: [
            Icon(icon, size: 16, color: tint),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: tint,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final action = onTap;
    if (action == null) return content;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: action,
        borderRadius: BorderRadius.circular(8),
        child: content,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Intro
// ---------------------------------------------------------------------------

class _IntroSection extends StatelessWidget {
  const _IntroSection({required this.info, required this.palette});

  final BookInfo info;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final desc = info.description.trim();
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(text: '作品简介', palette: p),
          const SizedBox(height: 8),
          if (desc.isEmpty)
            Text(
              '暂无作品简介。',
              style: TextStyle(
                fontSize: 14,
                height: 1.7,
                color: p.inkSecondary,
              ),
            )
          else
            ReadMoreText(
              desc,
              trimLines: 2,
              trimMode: TrimMode.Line,
              colorClickableText: p.inkTertiary,
              trimCollapsedText: '展开',
              trimExpandedText: '收起',
              style: TextStyle(
                fontSize: 14,
                height: 1.7,
                color: p.ink.withValues(alpha: 0.92),
              ),
              moreStyle: TextStyle(fontSize: 12, color: p.inkTertiary),
              lessStyle: TextStyle(fontSize: 12, color: p.inkTertiary),
            ),
        ],
      ),
    );
  }
}

class _EditorialBinding extends StatelessWidget {
  const _EditorialBinding({required this.info, required this.palette});

  final BookInfo info;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final editor = info.editorName.trim();
    final team = info.teamName.trim();
    const iconSize = 38.0;
    return ColoredBox(
      color: p.sheet,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.sectionAccent.withValues(alpha: p.dark ? 0.12 : 0.06),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          spacing: 10,
          children: [
            Container(
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                color: p.sectionAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                RemixIcons.quill_pen_line,
                size: 20,
                color: p.sectionAccent,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    editor.isEmpty ? '编辑团队' : '本书编辑',
                    style: TextStyle(fontSize: 12, color: p.inkSecondary),
                  ),
                  Text(
                    editor.isEmpty ? team : editor,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                  if (editor.isNotEmpty && team.isNotEmpty)
                    Text(
                      '编辑团队 · $team',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.inkSecondary),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogPreview extends StatelessWidget {
  const _CatalogPreview({
    required this.info,
    required this.palette,
    required this.onTap,
  });

  final BookInfo info;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final latest = info.latestChapter.trim();
    final status = info.status.trim();
    final update = _shortDate(info.updatedAt);
    return Material(
      color: p.sheet,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: p.hairline)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Row(
            spacing: 10,
            children: [
              Icon(RemixIcons.list_unordered, size: 20, color: p.sectionAccent),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Text(
                      '查看目录',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                    if (latest.isNotEmpty)
                      Text(
                        '最新 · $latest',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: p.inkSecondary),
                      ),
                    Text(
                      [
                        if (info.chapterCount > 0) '共${info.chapterCount}章',
                        if (status.isNotEmpty) status,
                        if (update.isNotEmpty) '$update 更新',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.inkSecondary),
                    ),
                  ],
                ),
              ),
              Icon(
                CupertinoIcons.chevron_right,
                size: 14,
                color: p.inkSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EngagementSection extends StatelessWidget {
  const _EngagementSection({
    required this.palette,
    required this.support,
    required this.onSupport,
  });

  final AppPalette palette;
  final PlatformBookSupport support;
  final ValueChanged<PlatformTicket?> onSupport;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final actions = [
      for (final ticket in PlatformTicket.values)
        if (support.tickets[ticket] case final count?)
          (
            ticket,
            '投${ticket.label}',
            '${ticket == PlatformTicket.monthly ? '本月' : '累计'} $count 张',
          ),
      if (support.tipCoins case final coins?) (null, '打赏', '累计 $coins 金币'),
    ];
    return ColoredBox(
      color: p.sheet,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('支持作品', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (ticket, label, total) in actions)
                  OutlinedButton(
                    onPressed: () => onSupport(ticket),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(label),
                          Text(
                            total,
                            style: TextStyle(
                              fontSize: 12,
                              color: p.inkSecondary,
                            ),
                          ),
                        ],
                      ),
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

class _AuthorSection extends StatelessWidget {
  const _AuthorSection({required this.info, required this.palette});

  final BookInfo info;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: _SectionTitle(text: '关于作者', palette: p),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              info.author.trim().isEmpty ? '佚名' : info.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 16, color: p.ink),
                            ),
                          ),
                          if (info.authorTitle.isNotEmpty) ...[
                            const SizedBox(width: 5),
                            Flexible(
                              child: _Tag(text: info.authorTitle, palette: p),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        info.authorBio.trim().isEmpty
                            ? '暂无作者简介'
                            : info.authorBio,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: p.inkTertiary),
                      ),
                    ],
                  ),
                ),
                for (final book in info.relatedBooks.take(2)) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: PicWidget(book.coverUrl, width: 29, height: 39),
                  ),
                  const SizedBox(width: 4),
                ],
                Container(
                  width: 40,
                  height: 39,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.fillStrong,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    '${info.authorBookCount}部',
                    style: TextStyle(fontSize: 11, color: p.inkSecondary),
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

class _FansSection extends StatelessWidget {
  const _FansSection({required this.palette, required this.support});

  final AppPalette palette;
  final PlatformBookSupport support;

  @override
  Widget build(BuildContext context) => Material(
    color: palette.sheet,
    child: ExpansionTile(
      title: const Text('粉丝贡献榜'),
      subtitle: support.fans.isEmpty ? const Text('暂无打赏记录') : null,
      initiallyExpanded: true,
      children: [
        for (final (index, fan) in support.fans.indexed)
          ListTile(
            dense: true,
            leading: Text('${index + 1}'),
            title: Text(
              fan.nickname,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text('${fan.coins} 金币'),
          ),
      ],
    ),
  );
}

class _RedPacketSection extends StatelessWidget {
  const _RedPacketSection({required this.palette, required this.onTap});

  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
    color: palette.sheet,
    child: Pressable(
      onTap: onTap,
      haptic: false,
      child: SizedBox(
        height: 53,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(
                RemixIcons.gift_2_fill,
                size: 20,
                color: palette.sectionAccent,
              ),
              const SizedBox(width: 7),
              Text('发红包', style: TextStyle(fontSize: 15, color: palette.ink)),
              const Spacer(),
              Icon(
                CupertinoIcons.chevron_right,
                size: 13,
                color: palette.inkTertiary,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CommentSection extends StatefulWidget {
  const _CommentSection({
    required this.palette,
    required this.controller,
    required this.onSubmit,
  });

  final AppPalette palette;
  final TextEditingController controller;
  final VoidCallback onSubmit;

  @override
  State<_CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends State<_CommentSection> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_update);
  }

  @override
  void didUpdateWidget(covariant _CommentSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_update);
      widget.controller.addListener(_update);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_update);
    super.dispose();
  }

  void _update() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final count = widget.controller.text.characters.length;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(text: '发表评论', palette: p),
          const SizedBox(height: 10),
          TextField(
            controller: widget.controller,
            maxLength: 360,
            maxLines: 4,
            minLines: 4,
            decoration: InputDecoration(
              counterText: '',
              border: const OutlineInputBorder(borderRadius: BorderRadius.zero),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: BorderSide(color: p.hairline),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: BorderSide(color: p.accent),
              ),
              contentPadding: const EdgeInsets.all(8),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton(
                onPressed: widget.onSubmit,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(3),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: const Text('提交评论'),
              ),
              const Spacer(),
              Text(
                '剩余字数: ',
                style: TextStyle(fontSize: 11, color: p.inkSecondary),
              ),
              Text(
                '${360 - count}',
                style: TextStyle(fontSize: 16, color: p.sectionAccent),
              ),
              Text(
                '/360',
                style: TextStyle(fontSize: 11, color: p.inkSecondary),
              ),
            ],
          ),
          const SizedBox(height: 30),
          Center(
            child: Text(
              '暂无评论，快来抢占头条吧！',
              style: TextStyle(fontSize: 12, color: p.inkSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text, required this.palette});

  final String text;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          margin: const EdgeInsets.only(right: 7),
          decoration: BoxDecoration(
            color: palette.sectionAccent,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
        Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: palette.ink,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom bar
// ---------------------------------------------------------------------------

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.palette,
    required this.bottomInset,
    required this.hasProgress,
    required this.onListen,
    required this.onRead,
  });

  final AppPalette palette;
  final double bottomInset;
  final bool hasProgress;
  final VoidCallback onListen;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: EdgeInsets.fromLTRB(6, 5, 6, 5 + bottomInset),
      decoration: BoxDecoration(
        color: p.sheet,
        border: Border(top: BorderSide(color: p.hairline, width: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              onTap: onListen,
              scale: 0.97,
              haptic: false,
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(CupertinoIcons.headphones, size: 17, color: p.ink),
                    const SizedBox(width: 5),
                    Text('听书', style: TextStyle(fontSize: 15, color: p.ink)),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Pressable(
              onTap: onRead,
              scale: 0.98,
              haptic: false,
              child: Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.cta,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Text(
                  hasProgress ? '继续阅读' : '开始阅读',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: p.onCta,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Formatting
// ---------------------------------------------------------------------------

String _formatCount(int n) {
  if (n >= 10000) {
    final v = n / 10000;
    return v >= 10 ? '${v.toStringAsFixed(0)}万' : '${v.toStringAsFixed(1)}万';
  }
  if (n >= 1000) {
    return '${(n / 1000).toStringAsFixed(1)}k';
  }
  return '$n';
}

String _shortDate(String raw) {
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) return raw.trim();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(parsed.month)}-${two(parsed.day)}';
}
