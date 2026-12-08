import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/route/routes.dart';
import 'package:book/view/person/profile_page.dart';
import 'package:book/store/providers.dart';
import 'package:book/widgets/pressable.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:readmore/readmore.dart';
import 'package:remixicon/remixicon.dart';

/// 书籍详情：对齐 WAP 的扁平白底信息流 + 底部听书 / 阅读双按钮。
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
                  onSubscribe: _comingSoon,
                  onCatalog: _openChapters,
                ),
              ),
              _IntroSection(info: info, palette: p),
              const SizedBox(height: 8),
              _EngagementSection(
                palette: p,
                recommendationCount: info.recommendationCount,
                onNotice: _comingSoon,
              ),
              const SizedBox(height: 8),
              _AuthorSection(info: info, palette: p, onCatalog: _openChapters),
              const SizedBox(height: 8),
              _FansSection(palette: p),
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

  void _toggleShelf() {
    ref.read(shelfModelProvider).modifyShelf(book);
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
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Container(
              height: 58,
              decoration: BoxDecoration(
                border: Border.all(color: p.hairline),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    const Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SkeletonBox(width: 20, height: 20, radius: 10),
                          SizedBox(height: 5),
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
      padding: const EdgeInsets.all(12),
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
                        fontSize: 16,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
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
    final items = [
      _ActionItem(
        icon: inShelf ? CupertinoIcons.bookmark_fill : CupertinoIcons.bookmark,
        label: inShelf ? '已收藏' : '收藏',
        tint: inShelf ? p.accent : p.ink,
        onTap: onShelf,
      ),
      _ActionItem(
        icon: RemixIcons.bookmark_2_line,
        label: '订阅',
        tint: p.ink,
        onTap: onSubscribe,
      ),
      _ActionItem(
        icon: RemixIcons.list_unordered,
        label: '目录',
        tint: p.ink,
        onTap: onCatalog,
      ),
      if (signed)
        _ActionItem(
          icon: RemixIcons.file_list_3_fill,
          label: '签约作品',
          tint: p.ink,
          onTap: null,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.sheet.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              for (final item in items)
                Expanded(child: _ActionCell(item: item)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionItem {
  const _ActionItem({
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback? onTap;
}

class _ActionCell extends StatelessWidget {
  const _ActionCell({required this.item});

  final _ActionItem item;

  @override
  Widget build(BuildContext context) {
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 74),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(item.icon, size: 30, color: item.tint),
            const SizedBox(height: 3),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                height: 1.5,
                color: item.tint,
              ),
            ),
          ],
        ),
      ),
    );
    final onTap = item.onTap;
    if (onTap == null) return content;
    return Pressable(onTap: onTap, scale: 0.94, haptic: false, child: content);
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
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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

class _EngagementSection extends StatelessWidget {
  const _EngagementSection({
    required this.palette,
    required this.recommendationCount,
    required this.onNotice,
  });

  final AppPalette palette;
  final int recommendationCount;
  final VoidCallback onNotice;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final icons = [
      (RemixIcons.ticket_2_line, '—', '月票'),
      (RemixIcons.vip_crown_line, '—', '打赏'),
      (RemixIcons.medal_line, '$recommendationCount', '推荐'),
      (RemixIcons.timer_line, '—', '催更'),
    ];
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
      child: Column(
        children: [
          Row(
            children: [
              Icon(RemixIcons.award_fill, size: 36, color: p.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('书籍荣誉', style: TextStyle(fontSize: 14, color: p.ink)),
                    Text(
                      '暂无荣誉',
                      style: TextStyle(fontSize: 11, color: p.inkTertiary),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 54, color: p.hairline),
              const SizedBox(width: 10),
              Icon(RemixIcons.user_3_fill, size: 30, color: p.inkTertiary),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('角色卡', style: TextStyle(fontSize: 12, color: p.ink)),
                    Text(
                      '暂无角色资料',
                      style: TextStyle(fontSize: 10, color: p.inkTertiary),
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: onNotice,
                haptic: false,
                child: Column(
                  children: [
                    Text(
                      '更多角色',
                      style: TextStyle(fontSize: 10, color: p.inkSecondary),
                    ),
                    Icon(
                      CupertinoIcons.chevron_right,
                      size: 12,
                      color: p.inkTertiary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (icon, count, label) in icons)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: Pressable(
                      onTap: onNotice,
                      haptic: false,
                      child: Container(
                        height: 74,
                        decoration: BoxDecoration(
                          color: p.fill,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(icon, size: 19, color: p.inkSecondary),
                            const SizedBox(height: 6),
                            Text(
                              '$count $label',
                              style: TextStyle(fontSize: 12, color: p.ink),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AuthorSection extends StatelessWidget {
  const _AuthorSection({
    required this.info,
    required this.palette,
    required this.onCatalog,
  });

  final BookInfo info;
  final AppPalette palette;
  final VoidCallback onCatalog;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 13, 12, 13),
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
          Divider(height: 1, color: p.hairline),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
            child: Row(
              children: [
                _PersonLabel(
                  title: '本书编辑',
                  name: info.editorName.isEmpty ? '暂无公开资料' : info.editorName,
                  palette: p,
                ),
                Container(width: 1, height: 34, color: p.hairline),
                _PersonLabel(
                  title: '编辑团队',
                  name: info.teamName.isEmpty ? '暂无团队资料' : info.teamName,
                  palette: p,
                ),
              ],
            ),
          ),
          Pressable(
            onTap: onCatalog,
            haptic: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 13, 12, 13),
              child: Row(
                children: [
                  Text('目录', style: TextStyle(fontSize: 16, color: p.ink)),
                  const Spacer(),
                  Text(
                    '${info.chapterCount}章 · ${info.status.isEmpty ? '连载' : info.status}',
                    style: TextStyle(fontSize: 12, color: p.inkTertiary),
                  ),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 13,
                    color: p.inkTertiary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonLabel extends StatelessWidget {
  const _PersonLabel({
    required this.title,
    required this.name,
    required this.palette,
  });

  final String title;
  final String name;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 13, color: palette.inkSecondary),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: palette.inkTertiary),
                ),
              ],
            ),
          ),
          Icon(RemixIcons.user_3_fill, size: 28, color: palette.inkTertiary),
        ],
      ),
    ),
  );
}

class _FansSection extends StatelessWidget {
  const _FansSection({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 13, 12, 16),
      child: Column(
        children: [
          Row(
            children: [
              Text('粉丝贡献榜', style: TextStyle(fontSize: 14, color: p.ink)),
              const Spacer(),
              Text(
                '暂无贡献记录',
                style: TextStyle(fontSize: 10, color: p.inkTertiary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            RemixIcons.user_3_fill,
                            size: 42,
                            color: p.inkTertiary,
                          ),
                          Positioned(
                            top: -5,
                            left: -4,
                            child: Icon(
                              RemixIcons.vip_crown_fill,
                              size: 18,
                              color: [
                                const Color(0xFFBACEDA),
                                const Color(0xFFF5CE56),
                                const Color(0xFFCFA675),
                              ][i],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '虚位以待',
                        style: TextStyle(fontSize: 11, color: p.inkSecondary),
                      ),
                      Text(
                        '暂无贡献',
                        style: TextStyle(fontSize: 10, color: p.inkTertiary),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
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
