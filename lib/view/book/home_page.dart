import 'dart:async';
import 'dart:ui' as ui;

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/model/home_model.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/category_page.dart';
import 'package:book/view/book/platform_book_list_page.dart';
import 'package:book/widgets/pressable.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:remixicon/remixicon.dart';

/// 首页（书城）：对齐 WAP 的「logo / 频道搜索 / 轮播 / 快捷入口 / 白色分区」。
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(homeModelProvider).ensureLoaded();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() => ref.read(homeModelProvider).load();

  void _openSearch() {
    Routes.navigateTo(context, Routes.search, params: {
      'type': 'book',
      'name': '',
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final model = ref.watch(homeModelProvider);
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _HomeHeader(
              model: model,
              palette: p,
              onSearch: _openSearch,
            ),
            if (model.loading && model.banners.isNotEmpty)
              LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.transparent,
                color: p.accent,
              ),
            Expanded(
              child: model.banners.isEmpty && model.loading
                  ? const _HomeSkeleton()
                  : model.banners.isEmpty && model.error != null
                  ? _ErrorView(message: model.error!, onRetry: _refresh)
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      color: p.accent,
                      backgroundColor: p.sheet,
                      displacement: 18,
                      child: _HomeBody(
                        model: model,
                        controller: _scroll,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header
// ---------------------------------------------------------------------------

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.model,
    required this.palette,
    required this.onSearch,
  });

  final HomeModel model;
  final AppPalette palette;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        children: [
          Row(
            children: [
              _ChannelSwitch(model: model, palette: p),
              const SizedBox(width: 8),
              Expanded(
                child: Pressable(
                  scale: 0.99,
                  haptic: false,
                  onTap: onSearch,
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.only(left: 12),
                    decoration: BoxDecoration(
                      color: p.fill,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '搜索：书名/作者',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: p.inkTertiary,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 36,
                          height: 34,
                          child: Icon(
                            CupertinoIcons.search,
                            size: 17,
                            color: p.inkSecondary,
                          ),
                        ),
                      ],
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

/// WAP 首页的男频 / 女频胶囊。
class _ChannelSwitch extends ConsumerWidget {
  const _ChannelSwitch({required this.model, required this.palette});

  final HomeModel model;
  final AppPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = palette;
    Widget item(String label, String value) {
      final active = model.channel == value;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => ref.read(homeModelProvider).switchChannel(value),
          child: Container(
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? p.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active
                    ? Colors.white
                    : (p.dark ? p.inkSecondary : const Color(0xFF244267)),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 96,
      height: 34,
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: p.dark ? p.fill : const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: p.dark ? p.hairline : const Color(0xFFC8D8EE),
        ),
      ),
      child: Row(children: [item('男频', 'boy'), item('女频', 'girl')]),
    );
  }
}

// ---------------------------------------------------------------------------
// Body
// ---------------------------------------------------------------------------

/// 首页骨架屏：结构与真实内容一致，数据返回后原地替换。
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SkeletonShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          // 轮播
          Container(
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
            height: 172,
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
            decoration: BoxDecoration(
              color: p.dark ? p.fill : const Color(0xFFF5F6F8),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.cardBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(width: 92, height: 146, radius: 3),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      SkeletonBox(width: 168, height: 20),
                      SizedBox(height: 10),
                      SkeletonBox(width: 96, height: 12),
                      Spacer(),
                      SkeletonBox(height: 12),
                      SizedBox(height: 8),
                      SkeletonBox(width: 190, height: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 快捷入口
          Container(
            color: p.sheet,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                for (var i = 0; i < 4; i++)
                  const Expanded(
                    child: Column(
                      children: [
                        SkeletonBox(width: 30, height: 30, radius: 15),
                        SizedBox(height: 5),
                        SkeletonBox(width: 24, height: 11),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          _section(p, titleWidth: 64, child: _coverRow(60, 134)),
          _section(p, titleWidth: 64, child: _categoryBlock()),
        ],
      ),
    );
  }

  Widget _section(
    AppPalette p, {
    required double titleWidth,
    required Widget child,
  }) {
    return Container(
      color: p.sheet,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 42,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  SkeletonBox(width: titleWidth, height: 16),
                  const Spacer(),
                  const SkeletonBox(width: 28, height: 12),
                ],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }

  Widget _coverRow(double width, double height) {
    return SizedBox(
      height: height,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 6; i++)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _tile(width),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(double width) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBox(width: width, height: width / 0.75, radius: 3),
        const SizedBox(height: 5),
        SkeletonBox(width: width, height: 11),
        const SizedBox(height: 4),
        SkeletonBox(width: width * 0.7, height: 10),
      ],
    );
  }

  Widget _categoryBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 34,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  const Padding(
                    padding: EdgeInsets.only(right: 18),
                    child: SkeletonBox(width: 40, height: 13),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            children: [
              for (var i = 0; i < 2; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SkeletonBox(width: 60, height: 80, radius: 3),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            SkeletonBox(width: 140, height: 14),
                            SizedBox(height: 8),
                            SkeletonBox(width: 90, height: 11),
                            SizedBox(height: 8),
                            SkeletonBox(height: 11),
                            SizedBox(height: 6),
                            SkeletonBox(width: 200, height: 11),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody({
    required this.model,
    required this.controller,
  });

  final HomeModel model;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (model.banners.isNotEmpty) _BannerCarousel(books: model.banners),
        const _QuickNav(),
        if (model.bestsellers.isNotEmpty)
          _CoverShelfSection(
            title: '畅销精品',
            action: '更多',
            onAction: () => openRankPage(context, 'sale', '畅销榜'),
            books: model.bestsellers,
          ),
        if (model.categoryShelves.isNotEmpty)
          _CategoryFeatureSection(shelves: model.categoryShelves),
        if (model.hotRank.isNotEmpty)
          _EditorPickSection(books: model.hotRank.take(6).toList()),
        if (model.latest.isNotEmpty)
          _CoverShelfSection(
            title: '火热连载',
            action: '更多',
            onAction: () => openLatestPage(context),
            books: model.latest,
          ),
        if (model.latest.isNotEmpty)
          _LatestList(
            books: model.latest.take(8).toList(),
            onMore: () => openLatestPage(context),
          ),
        if (model.newBooks.isNotEmpty)
          _RankListSection(
            title: '热度精选',
            books: model.newBooks.take(5).toList(),
            onMore: () => openRankPage(context, 'new', '新书榜'),
          ),
        const _Footer(),
        Center(
          child: Text(
            '网文自留地，作家避风港',
            style: TextStyle(fontSize: 10.5, color: p.inkTertiary),
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Banner
// ---------------------------------------------------------------------------

class _BannerCarousel extends StatefulWidget {
  const _BannerCarousel({required this.books});

  final List<PlatformBook> books;

  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _startAutoPlay();
  }

  @override
  void didUpdateWidget(covariant _BannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.books.length != widget.books.length) {
      _index = 0;
      _startAutoPlay();
    }
  }

  void _startAutoPlay() {
    _timer?.cancel();
    if (widget.books.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % widget.books.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      height: 172,
      decoration: BoxDecoration(
        color: p.dark ? p.fill : const Color(0xFFF5F6F8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.books.length,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (context, index) =>
                _BannerSlide(book: widget.books[index], palette: p),
          ),
          if (widget.books.length > 1)
            Positioned(
              right: 10,
              bottom: 6,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < widget.books.length; i++)
                    GestureDetector(
                      onTap: () => _controller.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                      ),
                      child: Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _index
                                ? (p.dark
                                      ? const Color(0xFFD5D9E2)
                                      : const Color(0xFF41485D))
                                : const Color(0xFFC5C6C8),
                            shape: BoxShape.circle,
                          ),
                        ),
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

class _BannerSlide extends StatelessWidget {
  const _BannerSlide({required this.book, required this.palette});

  final PlatformBook book;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final byline = [book.category, book.author]
        .where((value) => value.trim().isNotEmpty)
        .join(' / ');
    final summary = book.description.trim().isEmpty
        ? '暂无简介'
        : book.description.trim();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final coverWidth = (constraints.maxWidth * 0.27).clamp(86.0, 108.0);
          final textLeft = coverWidth + 16;
          return Stack(
            children: [
              Positioned(
                left: 16,
                top: 12,
                bottom: 14,
                width: coverWidth,
                child: Container(
                  decoration: BoxDecoration(
                    color: p.fillStrong,
                    boxShadow: p.coverShadow,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: PicWidget(
                    book.cover,
                    width: coverWidth,
                    height: constraints.maxHeight - 26,
                  ),
                ),
              ),
              Positioned(
                left: textLeft,
                right: 10,
                top: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title.isEmpty ? '未知书名' : book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      byline.isEmpty ? '山海书盟精选' : byline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: p.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: textLeft,
                right: 12,
                bottom: 20,
                height: 64,
                child: Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.55,
                    color: p.inkSecondary,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Quick nav
// ---------------------------------------------------------------------------

class _QuickNav extends StatelessWidget {
  const _QuickNav();

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final entries = [
      _QuickEntry(
        icon: RemixIcons.apps_2_fill,
        label: '分类',
        background: const Color(0xFFFFECD9),
        tint: const Color(0xFFAA592A),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CategoryPage()),
        ),
      ),
      _QuickEntry(
        icon: RemixIcons.bar_chart_2_fill,
        label: '排行',
        background: const Color(0xFFE9EDFB),
        tint: const Color(0xFF4B5C8A),
        onTap: () => openRankPage(context, 'sale', '排行榜'),
      ),
      _QuickEntry(
        icon: RemixIcons.book_open_fill,
        label: '畅读',
        background: const Color(0xFFDCF3E7),
        tint: const Color(0xFF3A8C69),
        onTap: () => openFinishedPage(context),
      ),
      _QuickEntry(
        icon: RemixIcons.search_2_fill,
        label: '淘书',
        background: const Color(0xFFFFE9E4),
        tint: const Color(0xFFD9573B),
        onTap: () => openLatestPage(context),
      ),
    ];
    return Container(
      color: p.sheet,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          for (final entry in entries)
            Expanded(child: _QuickEntryView(entry: entry, palette: p)),
        ],
      ),
    );
  }
}

class _QuickEntry {
  const _QuickEntry({
    required this.icon,
    required this.label,
    required this.background,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color tint;
  final VoidCallback onTap;
}

class _QuickEntryView extends StatelessWidget {
  const _QuickEntryView({required this.entry, required this.palette});

  final _QuickEntry entry;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: entry.onTap,
      scale: 0.94,
      haptic: false,
      child: Column(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.dark
                  ? entry.tint.withValues(alpha: 0.18)
                  : entry.background,
              shape: BoxShape.circle,
            ),
            child: Icon(entry.icon, size: 17, color: entry.tint),
          ),
          const SizedBox(height: 5),
          Text(
            entry.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: palette.dark
                  ? palette.inkSecondary
                  : const Color(0xFF373A40),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Section shells
// ---------------------------------------------------------------------------

/// WAP 白色分区：整块白底 + 42pt 标题行 + 12pt 内容留白。
class _WapSection extends StatelessWidget {
  const _WapSection({
    required this.title,
    this.action,
    this.onAction,
    required this.child,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      color: p.sheet,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 42,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  const Spacer(),
                  if (action != null)
                    Pressable(
                      onTap: onAction,
                      scale: 0.94,
                      haptic: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 2,
                        ),
                        child: Row(
                          children: [
                            Text(
                              action!,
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
            ),
          ),
          child,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Horizontal cover shelf
// ---------------------------------------------------------------------------

class _CoverShelfSection extends StatelessWidget {
  const _CoverShelfSection({
    required this.title,
    required this.action,
    required this.onAction,
    required this.books,
  });

  final String title;
  final String action;
  final VoidCallback onAction;
  final List<PlatformBook> books;

  @override
  Widget build(BuildContext context) {
    return _WapSection(
      title: title,
      action: action,
      onAction: onAction,
      child: SizedBox(
        height: 134,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: books.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) =>
              _CoverTile(book: books[index], width: 60),
        ),
      ),
    );
  }
}

class _CoverTile extends StatelessWidget {
  const _CoverTile({required this.book, this.width = 60});

  final PlatformBook book;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Pressable(
      scale: 0.95,
      haptic: false,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: PicWidget(
                book.cover,
                width: width,
                height: width / 0.75,
              ),
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: 32,
              child: Text(
                book.title.isEmpty ? '未知书名' : book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 16 / 11,
                  color: p.ink,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              [book.author, book.state]
                  .where((value) => value.trim().isNotEmpty)
                  .join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                height: 1.2,
                color: p.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Category feature (分类强推)
// ---------------------------------------------------------------------------

class _CategoryFeatureSection extends StatefulWidget {
  const _CategoryFeatureSection({required this.shelves});

  final List<PlatformCategoryShelf> shelves;

  @override
  State<_CategoryFeatureSection> createState() =>
      _CategoryFeatureSectionState();
}

class _CategoryFeatureSectionState extends State<_CategoryFeatureSection> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant _CategoryFeatureSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.shelves.length) _index = 0;
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final shelf = widget.shelves[_index];
    final featured = shelf.books.take(2).toList();
    final rest = shelf.books.skip(2).toList();
    return _WapSection(
      title: '分类强推',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: widget.shelves.length,
              separatorBuilder: (_, _) => const SizedBox(width: 18),
              itemBuilder: (context, index) {
                final active = index == _index;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _index = index),
                  child: Container(
                    padding: const EdgeInsets.only(top: 6, bottom: 5),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: active ? p.gold : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      widget.shelves[index].category,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active
                            ? (p.dark
                                  ? const Color(0xFFF0E8DC)
                                  : const Color(0xFF302821))
                            : p.inkSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Column(
              children: [
                for (final book in featured)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _FeaturedBookRow(book: book),
                  ),
              ],
            ),
          ),
          if (rest.isNotEmpty)
            SizedBox(
              height: 128,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: rest.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) =>
                    _CoverTile(book: rest[index], width: 56),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: Pressable(
                haptic: false,
                onTap: () => openCategoryPage(
                  context,
                  shelf.categoryId,
                  shelf.category,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '查看本分类全部作品',
                        style: TextStyle(
                          fontSize: 12,
                          color: p.accent,
                        ),
                      ),
                      Icon(
                        CupertinoIcons.chevron_right,
                        size: 11,
                        color: p.accent,
                      ),
                    ],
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

class _FeaturedBookRow extends StatelessWidget {
  const _FeaturedBookRow({required this.book});

  final PlatformBook book;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final meta = [book.author, book.state]
        .where((value) => value.trim().isNotEmpty)
        .join(' · ');
    return Pressable(
      scale: 0.985,
      haptic: false,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: PicWidget(book.cover, width: 60, height: 80),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title.isEmpty ? '未知书名' : book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: p.ink,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: p.inkSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  book.description.trim().isEmpty
                      ? '暂无简介'
                      : book.description.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: p.inkSecondary,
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

// ---------------------------------------------------------------------------
// Editor picks (编辑力荐)
// ---------------------------------------------------------------------------

class _EditorPickSection extends StatelessWidget {
  const _EditorPickSection({required this.books});

  final List<PlatformBook> books;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < books.length; i += 2) {
      final left = books[i];
      final right = i + 1 < books.length ? books[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _EditorPickCard(book: left, palette: p)),
              const SizedBox(width: 10),
              Expanded(
                child: right == null
                    ? const SizedBox.shrink()
                    : _EditorPickCard(book: right, palette: p),
              ),
            ],
          ),
        ),
      );
    }
    return _WapSection(
      title: '编辑力荐',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
        child: Column(children: rows),
      ),
    );
  }
}

class _EditorPickCard extends StatelessWidget {
  const _EditorPickCard({required this.book, required this.palette});

  final PlatformBook book;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Pressable(
      scale: 0.985,
      haptic: false,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: PicWidget(book.cover, width: 54, height: 72),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title.isEmpty ? '未知书名' : book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [book.category, book.author]
                      .where((value) => value.trim().isNotEmpty)
                      .join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: p.inkSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  book.description.trim().isEmpty
                      ? '暂无简介'
                      : book.description.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: p.inkTertiary,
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

// ---------------------------------------------------------------------------
// Rank list (热度精选)
// ---------------------------------------------------------------------------

class _RankListSection extends StatelessWidget {
  const _RankListSection({
    required this.title,
    required this.books,
    required this.onMore,
  });

  final String title;
  final List<PlatformBook> books;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _WapSection(
      title: title,
      action: '更多',
      onAction: onMore,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            for (var i = 0; i < books.length; i++) ...[
              if (i > 0) Divider(height: 17, color: p.hairline),
              _RankRow(book: books[i], rank: i + 1, palette: p),
            ],
          ],
        ),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.book,
    required this.rank,
    required this.palette,
  });

  final PlatformBook book;
  final int rank;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final meta = [
      book.author,
      book.category,
      if (book.words > 0) '${_formatWords(book.words)}字',
    ].where((value) => value.trim().isNotEmpty).join(' · ');
    return Pressable(
      scale: 0.985,
      haptic: false,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [ui.FontFeature.tabularFigures()],
                  color: rank <= 3 ? p.sectionAccent : p.inkTertiary,
                ),
              ),
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: PicWidget(book.cover, width: 44, height: 59),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title.isEmpty ? '未知书名' : book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: p.inkSecondary),
                ),
                if (book.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    book.description.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: p.inkTertiary),
                  ),
                ],
              ],
            ),
          ),
          if (book.subscribeCount > 0) ...[
            const SizedBox(width: 6),
            Text(
              '${_formatCount(book.subscribeCount)}收藏',
              style: TextStyle(fontSize: 10, color: p.inkTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Latest updates
// ---------------------------------------------------------------------------

class _LatestList extends StatelessWidget {
  const _LatestList({required this.books, required this.onMore});

  final List<PlatformBook> books;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _WapSection(
      title: '最近更新',
      action: '更多',
      onAction: onMore,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            for (var i = 0; i < books.length; i++) ...[
              if (i > 0) Divider(height: 17, color: p.hairline),
              _LatestRow(book: books[i], palette: p),
            ],
          ],
        ),
      ),
    );
  }
}

class _LatestRow extends StatelessWidget {
  const _LatestRow({required this.book, required this.palette});

  final PlatformBook book;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final meta = [book.author, book.category]
        .where((value) => value.trim().isNotEmpty)
        .join(' · ');
    return Pressable(
      scale: 0.985,
      haptic: false,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: PicWidget(book.cover, width: 44, height: 59),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title.isEmpty ? '未知书名' : book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: p.inkSecondary),
                ),
                if (book.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    book.description.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: p.inkTertiary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _shortTime(book.updateTime),
            style: TextStyle(fontSize: 10, color: p.inkTertiary),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Footer & error
// ---------------------------------------------------------------------------

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(width: 18, height: 0.5, color: p.hairline),
          const SizedBox(width: 10),
          Text(
            '已经到底啦',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0.4,
              color: p.inkTertiary,
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 18, height: 0.5, color: p.hairline),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: p.fill, shape: BoxShape.circle),
            child: Icon(
              CupertinoIcons.wifi_slash,
              size: 26,
              color: p.inkTertiary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: p.inkSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Pressable(
            onTap: () => onRetry(),
            scale: 0.95,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Text(
                '重新加载',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Formatting & navigation helpers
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

/// 作品字数：中文习惯以「万」为单位。
String _formatWords(int n) {
  if (n >= 10000) {
    final v = n / 10000;
    return v >= 10 ? '${v.toStringAsFixed(0)}万' : '${v.toStringAsFixed(1)}万';
  }
  return '$n';
}

String _shortTime(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(parsed.month)}-${two(parsed.day)}';
}

void openRankPage(BuildContext context, String type, String title) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlatformBookListPage(
        title: title,
        showRank: true,
        loadPage: (page) async {
          final list = await PlatformApi.instance.rank(
            type: type,
            period: type == 'new' ? 'month' : 'week',
          );
          return PlatformBookPage(list: list, page: 1, pages: 1);
        },
      ),
    ),
  );
}

void openFinishedPage(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlatformBookListPage(
        title: '完本精选',
        loadPage: (page) => PlatformApi.instance.books(
          state: 'finished',
          sort: 'hot',
          page: page,
        ),
      ),
    ),
  );
}

void openLatestPage(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlatformBookListPage(
        title: '最近更新',
        loadPage: (page) => PlatformApi.instance.books(
          sort: 'update',
          page: page,
        ),
      ),
    ),
  );
}

void openCategoryPage(BuildContext context, int categoryId, String name) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlatformBookListPage(
        title: name,
        loadPage: (page) => PlatformApi.instance.books(
          categoryId: categoryId,
          sort: 'hot',
          page: page,
        ),
      ),
    ),
  );
}
