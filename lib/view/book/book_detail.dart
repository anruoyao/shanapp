import 'dart:convert';

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/route/routes.dart';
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

  const BookDetail(this._bookInfo, {super.key});

  @override
  ConsumerState<BookDetail> createState() => _BookDetailState();
}

class _BookDetailState extends ConsumerState<BookDetail> {
  late Book book;

  BookInfo get info => widget._bookInfo;

  @override
  void initState() {
    super.initState();
    book = info.toBook();
  }

  @override
  Widget build(BuildContext context) {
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
              _TopBar(palette: p, title: _displayText(info.name, fallback: '书籍详情')),
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: const EdgeInsets.only(bottom: 20),
                  children: [
                    _BookHeader(info: info, palette: p),
                    _ActionRow(
                      palette: p,
                      inShelf: ref
                          .watch(shelfModelProvider)
                          .inShelf(info.id),
                      onShelf: _toggleShelf,
                      onSubscribe: _comingSoon,
                      onCatalog: _openChapters,
                      onShare: _comingSoon,
                    ),
                    const SizedBox(height: 8),
                    _IntroSection(info: info, palette: p),
                    const SizedBox(height: 8),
                    _CatalogSection(
                      info: info,
                      palette: p,
                      onOpen: _openRead,
                      onOpenAll: _openChapters,
                    ),
                    if (info.relatedBooks.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _RelatedSection(
                        books: info.relatedBooks,
                        palette: p,
                      ),
                    ],
                    const SizedBox(height: 8),
                    _BookInfoSection(info: info, palette: p),
                    const SizedBox(height: 20),
                    Center(
                      child: Text(
                        '山海书盟 · 网文自留地，作家避风港',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: p.inkTertiary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _BottomBar(
          palette: p,
          bottomInset: bottomInset,
          onListen: _comingSoon,
          onRead: _openRead,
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

  Future<void> _openRead() async {
    Book? b = await BookRepository.instance.getById(book.id);
    if (!mounted) return;
    Routes.navigateTo(
      context,
      Routes.read,
      params: {
        'read': jsonEncode(b ?? book),
      },
    );
  }

  void _openChapters() {
    Routes.navigateTo(
      context,
      Routes.chapters,
      params: {'chapters': jsonEncode(info)},
    );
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
  const PlatformBookDetailPage({super.key, required this.bookId});

  final int bookId;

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
      final detail = await PlatformApi.instance.book(widget.bookId);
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
    if (info != null) return BookDetail(info);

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
              _TopBar(palette: p, title: '书籍详情'),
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
  const _TopBar({required this.palette, required this.title});

  final AppPalette palette;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      height: 44,
      color: p.sheet,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Pressable(
            onTap: () => Navigator.of(context).maybePop(),
            haptic: false,
            child: SizedBox(
              width: 40,
              height: 44,
              child: Icon(
                CupertinoIcons.chevron_back,
                size: 21,
                color: p.ink,
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
          Pressable(
            onTap: () => Routes.navigateTo(context, Routes.search, params: {
              'type': 'book',
              'name': '',
            }),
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
                RemixIcons.more_2_line,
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
              Clipboard.setData(ClipboardData(text: title));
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

class _BookHeader extends StatelessWidget {
  const _BookHeader({required this.info, required this.palette});

  final BookInfo info;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final category = info.category.trim();
    final author = info.author.trim();
    final status = info.status.trim();
    final byline = [category, author]
        .where((value) => value.isNotEmpty)
        .join(' / ');
    final stats = <String>[
      if (info.ratingCount > 0) '${_formatCount(info.ratingCount)}人气',
      if (info.rating > 0) '${info.rating.toStringAsFixed(1)}分',
    ].join(' · ');
    final update = _shortDate(info.updatedAt);
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              boxShadow: p.coverShadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: PicWidget(info.coverUrl, width: 84, height: 112),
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
                    fontSize: 17,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  byline.isEmpty ? '山海书盟' : byline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.inkSecondary),
                ),
                if (stats.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    stats,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (status.isNotEmpty)
                      _Tag(text: status, palette: p),
                    if (category.isNotEmpty)
                      _Tag(text: category, palette: p),
                    if (update.isNotEmpty)
                      _Tag(text: '更新 $update', palette: p),
                  ],
                ),
              ],
            ),
          ),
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
        style: TextStyle(
          fontSize: 10.5,
          color: palette.inkSecondary,
        ),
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
    required this.onShelf,
    required this.onSubscribe,
    required this.onCatalog,
    required this.onShare,
  });

  final AppPalette palette;
  final bool inShelf;
  final VoidCallback onShelf;
  final VoidCallback onSubscribe;
  final VoidCallback onCatalog;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final items = [
      _ActionItem(
        icon: inShelf
            ? CupertinoIcons.bookmark_fill
            : CupertinoIcons.bookmark,
        label: inShelf ? '已收藏' : '收藏',
        tint: inShelf ? p.accent : p.ink,
        onTap: onShelf,
      ),
      _ActionItem(
        icon: CupertinoIcons.bell,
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
      _ActionItem(
        icon: CupertinoIcons.share,
        label: '分享',
        tint: p.ink,
        onTap: onShare,
      ),
    ];
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: p.hairline),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                Container(width: 0.5, height: 34, color: p.hairline),
              Expanded(child: _ActionCell(item: items[i], palette: p)),
            ],
          ],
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
  final VoidCallback onTap;
}

class _ActionCell extends StatelessWidget {
  const _ActionCell({required this.item, required this.palette});

  final _ActionItem item;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: item.onTap,
      scale: 0.94,
      haptic: false,
      child: SizedBox(
        height: 58,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(item.icon, size: 20, color: item.tint),
            const SizedBox(height: 4),
            Text(
              item.label,
              style: TextStyle(
                fontSize: 11.5,
                color: palette.inkSecondary,
              ),
            ),
          ],
        ),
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
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(text: '作品简介', palette: p),
          const SizedBox(height: 10),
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
              trimLines: 3,
              trimMode: TrimMode.Line,
              colorClickableText: p.inkTertiary,
              trimCollapsedText: '展开',
              trimExpandedText: '收起',
              style: TextStyle(
                fontSize: 14,
                height: 1.7,
                color: p.ink.withValues(alpha: 0.92),
              ),
              moreStyle: TextStyle(
                fontSize: 12,
                color: p.inkTertiary,
              ),
              lessStyle: TextStyle(
                fontSize: 12,
                color: p.inkTertiary,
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
// Catalog
// ---------------------------------------------------------------------------

class _CatalogSection extends StatelessWidget {
  const _CatalogSection({
    required this.info,
    required this.palette,
    required this.onOpen,
    required this.onOpenAll,
  });

  final BookInfo info;
  final AppPalette palette;
  final VoidCallback onOpen;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final latest = info.latestChapter.trim();
    final time = _shortDate(info.updatedAt);
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SectionTitle(text: '目录', palette: p),
              const Spacer(),
              Pressable(
                onTap: onOpenAll,
                haptic: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(
                        '查看全部',
                        style: TextStyle(
                          fontSize: 12,
                          color: p.inkSecondary,
                        ),
                      ),
                      Icon(
                        CupertinoIcons.chevron_right,
                        size: 11,
                        color: p.inkTertiary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Pressable(
            onTap: onOpen,
            scale: 0.99,
            haptic: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: p.fill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Icon(
                    RemixIcons.book_2_line,
                    size: 18,
                    color: p.accent,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          latest.isEmpty ? '开始阅读' : latest,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          time.isEmpty ? '最新章节' : '更新于 $time',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: p.inkSecondary,
                          ),
                        ),
                      ],
                    ),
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

// ---------------------------------------------------------------------------
// Related books
// ---------------------------------------------------------------------------

class _RelatedSection extends StatelessWidget {
  const _RelatedSection({required this.books, required this.palette});

  final List<Book> books;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(text: '作者其他作品', palette: p),
          const SizedBox(height: 10),
          SizedBox(
            height: 126,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: books.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = books[index];
                return SizedBox(
                  width: 60,
                  child: Pressable(
                    scale: 0.95,
                    haptic: false,
                    onTap: () {
                      final id = int.tryParse(item.bookUrl.trim());
                      if (id != null) {
                        openPlatformBookDetail(context, id);
                      } else {
                        BotToast.showText(text: '该书籍暂无详情');
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: PicWidget(
                            item.coverUrl,
                            width: 60,
                            height: 80,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.4,
                            color: p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Book info
// ---------------------------------------------------------------------------

class _BookInfoSection extends StatelessWidget {
  const _BookInfoSection({required this.info, required this.palette});

  final BookInfo info;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final rows = <(String, String)>[
      if (info.category.trim().isNotEmpty) ('分类', info.category.trim()),
      if (info.status.trim().isNotEmpty) ('状态', info.status.trim()),
      if (_shortDate(info.updatedAt).isNotEmpty)
        ('更新', _shortDate(info.updatedAt)),
      if (info.rating > 0) ('评分', info.rating.toStringAsFixed(1)),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(text: '作品信息', palette: p),
          const SizedBox(height: 8),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: p.hairline),
            SizedBox(
              height: 38,
              child: Row(
                children: [
                  SizedBox(
                    width: 56,
                    child: Text(
                      rows[i].$1,
                      style: TextStyle(
                        fontSize: 12,
                        color: p.inkTertiary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      rows[i].$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: p.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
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
    required this.onListen,
    required this.onRead,
  });

  final AppPalette palette;
  final double bottomInset;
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
                    Icon(
                      CupertinoIcons.headphones,
                      size: 17,
                      color: p.ink,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '听书',
                      style: TextStyle(
                        fontSize: 15,
                        color: p.ink,
                      ),
                    ),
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
                  '立即阅读',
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
