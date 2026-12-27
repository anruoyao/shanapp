import 'dart:async';
import 'dart:math' as math;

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
import 'package:book/view/book/platform_rank_page.dart';
import 'package:book/view/system/activity_choice.dart';
import 'package:book/widgets/pressable.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:remixicon/remixicon.dart';

/// 书城首页：分频道发现作品、榜单、分类与最近更新。
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key, this.active = true});

  final bool active;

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
    Routes.navigateTo(
      context,
      Routes.search,
      params: {'type': 'book', 'name': ''},
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final model = ref.watch(homeModelProvider);
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            ColoredBox(
              color: p.sheet,
              child: SafeArea(
                bottom: false,
                child: _HomeHeader(
                  model: model,
                  palette: p,
                  onSearch: _openSearch,
                ),
              ),
            ),
            if (widget.active && model.home != null) const ActivityNotice(),
            if (model.loading && model.home != null)
              LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.transparent,
                color: p.accent,
              ),
            Expanded(
              child: model.home == null && model.error == null
                  ? const _HomeSkeleton()
                  : model.home == null
                  ? _ErrorView(message: model.error!, onRetry: _refresh)
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      color: p.accent,
                      backgroundColor: p.sheet,
                      displacement: 18,
                      child: _HomeBody(
                        home: model.home!,
                        controller: _scroll,
                        active: widget.active,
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
    return Padding(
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
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: p.fill,
                      borderRadius: BorderRadius.circular(21),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          CupertinoIcons.search,
                          size: 17,
                          color: p.inkSecondary,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '搜索书名、作者',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: p.inkSecondary,
                            ),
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

class _ChannelSwitch extends StatelessWidget {
  const _ChannelSwitch({required this.model, required this.palette});

  final HomeModel model;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedColor =
        theme.bottomNavigationBarTheme.selectedItemColor ?? palette.ink;
    final labelStyle = theme.textTheme.titleSmall;

    Widget tab(String label, String value) {
      final selected = model.channel == value;
      return MergeSemantics(
        child: Semantics(
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: TextButton(
            onPressed: () => unawaited(model.switchChannel(value)),
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: selected ? selectedColor : palette.inkSecondary,
              overlayColor: selectedColor,
              textStyle: labelStyle?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 3,
              children: [
                Text(label),
                Container(
                  width: 12,
                  height: 2,
                  decoration: BoxDecoration(
                    color: selected ? selectedColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [tab('男频', 'boy'), tab('女频', 'girl')],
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
            key: const ValueKey('home-banner-card'),
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
            height: _bannerCardHeight(context),
            decoration: BoxDecoration(
              color: p.sheet,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.cardBorder),
            ),
            child: ColoredBox(
              color: p.fill,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SkeletonBox(width: 92, height: 123, radius: 3),
                    const SizedBox(width: 8),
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
    required this.home,
    required this.controller,
    required this.active,
  });

  final PlatformHome home;
  final ScrollController controller;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ListView(
      key: PageStorageKey('store-${home.channel}'),
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (home.banners.isNotEmpty)
          _BannerCarousel(
            key: ValueKey((home.channel, home.banners.length)),
            books: home.banners,
            active: active,
          ),
        _QuickNav(channel: home.channel),
        _CoverShelfSection(
          title: '畅销精品',
          action: '畅销榜',
          onAction: () =>
              openRankPage(context, 'sale', '畅销榜', channel: home.channel),
          books: home.bestsellers,
          caption: (book) => book.author,
        ),
        _WapSection(
          title: '人气风向',
          child: home.trend.isEmpty
              ? const _EmptyShelf()
              : _TrendCarousel(
                  key: ValueKey(home.channel),
                  books: home.trend,
                  active: active,
                ),
        ),
        for (final (flag, title, layout) in [
          ('bjlj', '编辑力荐', _EditorialLayout.editor),
          ('rdjx', '热度精选', _EditorialLayout.stacked),
          ('hrlz', '火热连载', _EditorialLayout.serial),
          ('qljz', '潜力佳作', _EditorialLayout.potential),
        ])
          _EditorialShelf(
            title: title,
            books: home.recommendations[flag] ?? const [],
            layout: layout,
          ),
        if (home.categoryBooks.isNotEmpty)
          _CategoryFeatureSection(
            shelves: home.categoryBooks,
            channel: home.channel,
          ),
        _RankShortcuts(channel: home.channel),
        _LatestUpdates(books: home.latest, channel: home.channel),
        _CoverShelfSection(
          title: '新书速递',
          action: '更多',
          onAction: () => openRankPage(
            context,
            'new',
            '新书榜',
            channel: home.channel,
            period: 'all',
            signedOnly: true,
          ),
          books: home.newBooks,
          caption: (book) => book.author,
          emptyLabel: '暂无已签约新书',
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

const int _initialBannerPage = 10000;

double _bannerCardHeight(BuildContext context) => math.max(
  188.0,
  188 + (MediaQuery.textScalerOf(context).scale(14) - 14) * 5,
);

/// Maps an unbounded PageView index to a book in the repeating banner list.
int bannerBookIndexForPage(int pageIndex, int bookCount) {
  if (bookCount <= 0) {
    throw ArgumentError.value(bookCount, 'bookCount', 'must be greater than 0');
  }
  return pageIndex % bookCount;
}

/// Chooses a distant page that still displays the first banner book.
int bannerInitialPageForCount(int bookCount) {
  if (bookCount <= 0) {
    throw ArgumentError.value(bookCount, 'bookCount', 'must be greater than 0');
  }
  return (_initialBannerPage ~/ bookCount) * bookCount;
}

class _BannerCarousel extends StatefulWidget {
  const _BannerCarousel({required this.books, required this.active, super.key});

  final List<PlatformBook> books;
  final bool active;

  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  late final PageController _controller;
  Timer? _timer;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = widget.books.length > 1
        ? bannerInitialPageForCount(widget.books.length)
        : 0;
    _controller = PageController(initialPage: _page);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startAutoPlay();
  }

  @override
  void didUpdateWidget(covariant _BannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) _startAutoPlay();
  }

  void _startAutoPlay() {
    _timer?.cancel();
    if (!widget.active ||
        widget.books.length < 2 ||
        _activePointers.isNotEmpty ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted ||
          !_controller.hasClients ||
          _activePointers.isNotEmpty ||
          _controller.position.isScrollingNotifier.value) {
        return;
      }
      _controller.animateToPage(
        _page + 1,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  final Set<int> _activePointers = {};

  void _onPointerDown(PointerDownEvent event) {
    _activePointers.add(event.pointer);
    _timer?.cancel();
  }

  void _onPointerFinished(PointerEvent event) {
    _activePointers.remove(event.pointer);
    if (_activePointers.isEmpty) _startAutoPlay();
  }

  void _goToPage(int page) {
    _timer?.cancel();
    if (!_controller.hasClients) {
      _startAutoPlay();
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
      _startAutoPlay();
      return;
    }
    unawaited(
      _controller
          .animateToPage(
            page,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted && _activePointers.isEmpty) _startAutoPlay();
          }),
    );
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
    final selectedIndex = bannerBookIndexForPage(_page, widget.books.length);
    return Container(
      key: const ValueKey('home-banner-card'),
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      height: _bannerCardHeight(context),
      decoration: BoxDecoration(
        color: p.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ColoredBox(
        color: p.fill,
        child: Listener(
          onPointerDown: _onPointerDown,
          onPointerUp: _onPointerFinished,
          onPointerCancel: _onPointerFinished,
          child: Stack(
            children: [
              PageView.builder(
                key: const ValueKey('home-banner-page-view'),
                controller: _controller,
                physics: widget.books.length == 1
                    ? const NeverScrollableScrollPhysics()
                    : null,
                itemCount: widget.books.length == 1 ? 1 : null,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, page) => _BannerSlide(
                  book: widget
                      .books[bannerBookIndexForPage(page, widget.books.length)],
                  palette: p,
                ),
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
                          onTap: () {
                            final nextPage =
                                _page +
                                (i - selectedIndex + widget.books.length) %
                                    widget.books.length;
                            _goToPage(nextPage);
                          },
                          child: Semantics(
                            label: '第${i + 1}条推荐',
                            selected: i == selectedIndex,
                            button: true,
                            child: Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              child: Container(
                                width: i == selectedIndex ? 16 : 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: i == selectedIndex
                                      ? p.sectionAccent
                                      : p.inkSecondary.withValues(alpha: 0.32),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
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
    final byline = [
      book.category,
      book.author,
    ].where((value) => value.trim().isNotEmpty).join(' / ');
    final summary = book.description.trim().isEmpty
        ? '暂无简介'
        : book.description.trim();
    return Pressable(
      haptic: false,
      scale: 0.99,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final coverWidth = (constraints.maxWidth * 0.27).clamp(74.0, 108.0);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
            child: Row(
              children: [
                Container(
                  decoration: BoxDecoration(boxShadow: p.coverShadow),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: ColoredBox(
                      color: p.fill,
                      child: PicWidget(
                        book.cover,
                        width: coverWidth,
                        height: coverWidth / 0.75,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 13, left: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 5,
                      children: [
                        Text(
                          '本期精选',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.sectionAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          book.title.isEmpty ? '未知书名' : book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 19,
                            height: 1.26,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                        if (byline.isNotEmpty)
                          Text(
                            byline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: p.inkSecondary,
                            ),
                          ),
                        Flexible(
                          child: Text(
                            summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: p.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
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
  const _QuickNav({required this.channel});

  final String channel;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final entries = [
      _QuickEntry(
        icon: RemixIcons.apps_2_fill,
        label: '分类',
        background: const Color(0xFFFFECD9),
        tint: const Color(0xFFAA592A),
        onTap: () => _openDirectory(context, channel),
      ),
      _QuickEntry(
        icon: RemixIcons.bar_chart_2_fill,
        label: '排行',
        background: const Color(0xFFE9EDFB),
        tint: const Color(0xFF4B5C8A),
        onTap: () => openRankPage(context, 'sale', '排行榜', channel: channel),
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
            Expanded(
              child: _QuickEntryView(entry: entry, palette: p),
            ),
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

class _RankShortcuts extends StatelessWidget {
  const _RankShortcuts({required this.channel});

  final String channel;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _WapSection(
      title: '书城榜单',
      action: '全部榜单',
      onAction: () => openRankPage(context, 'sale', '排行榜', channel: channel),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          spacing: 8,
          children: [
            for (final (type, label, icon, tint) in [
              ('sale', '畅销榜', RemixIcons.fire_line, p.sectionAccent),
              ('month', '月票榜', RemixIcons.medal_line, p.gold),
              ('vote', '推荐榜', RemixIcons.thumb_up_line, p.accent),
            ])
              Expanded(
                child: Material(
                  color: tint.withValues(alpha: p.dark ? 0.13 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        openRankPage(context, type, label, channel: channel),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 13,
                        horizontal: 4,
                      ),
                      child: Column(
                        spacing: 6,
                        children: [
                          Icon(icon, color: tint, size: 22),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: p.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LatestUpdates extends StatelessWidget {
  const _LatestUpdates({required this.books, required this.channel});

  final List<PlatformBook> books;
  final String channel;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _WapSection(
      title: '最近更新',
      action: '更新榜',
      onAction: () => openRankPage(context, 'update', '更新榜', channel: channel),
      child: books.isEmpty
          ? const _EmptyShelf(label: '暂无更新作品')
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  for (final (index, book) in books.take(5).indexed) ...[
                    if (index > 0) Divider(height: 1, color: p.hairline),
                    Material(
                      color: p.sheet,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => openPlatformBookDetail(context, book.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            spacing: 10,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: PicWidget(
                                  book.cover,
                                  width: 36,
                                  height: 48,
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 4,
                                  children: [
                                    Text(
                                      book.title.trim().isEmpty
                                          ? '未知书名'
                                          : book.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: p.ink,
                                      ),
                                    ),
                                    Text(
                                      [book.author, book.category]
                                          .where(
                                            (value) => value.trim().isNotEmpty,
                                          )
                                          .join(' · '),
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
                              if (book.updateTime.trim().isNotEmpty)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 90,
                                  ),
                                  child: Text(
                                    _shortTime(book.updateTime),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.inkSecondary,
                                    ),
                                  ),
                                ),
                              Icon(
                                CupertinoIcons.chevron_right,
                                size: 12,
                                color: p.inkTertiary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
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
    required this.caption,
    this.emptyLabel = '暂无作品',
  });

  final String title;
  final String action;
  final VoidCallback onAction;
  final List<PlatformBook> books;
  final String Function(PlatformBook) caption;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    return _WapSection(
      title: title,
      action: action,
      onAction: onAction,
      child: books.isEmpty
          ? _EmptyShelf(label: emptyLabel)
          : SizedBox(
              height: 134,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: books.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _CoverTile(
                  book: books[index],
                  caption: caption(books[index]),
                ),
              ),
            ),
    );
  }
}

class _CoverTile extends StatelessWidget {
  const _CoverTile({required this.book, this.width = 60, this.caption});

  final PlatformBook book;
  final double width;
  final String? caption;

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
              child: PicWidget(book.cover, width: width, height: width / 0.75),
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: 32,
              child: Text(
                book.title.isEmpty ? '未知书名' : book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, height: 16 / 11, color: p.ink),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption ??
                  [
                    book.author,
                    book.state,
                  ].where((value) => value.trim().isNotEmpty).join(' · '),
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
  const _CategoryFeatureSection({required this.shelves, required this.channel});

  final List<PlatformCategoryShelf> shelves;
  final String channel;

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
      action: '全部分类',
      onAction: () => _openDirectory(context, widget.channel),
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
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CategoryWorksPage(
                      categoryId: shelf.categoryId,
                      categoryName: shelf.category,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '查看本分类全部作品',
                        style: TextStyle(fontSize: 12, color: p.accent),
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
    final meta = [
      book.author,
      book.state,
    ].where((value) => value.trim().isNotEmpty).join(' · ');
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
                    style: TextStyle(fontSize: 11.5, color: p.inkSecondary),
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

class _EmptyShelf extends StatelessWidget {
  const _EmptyShelf({this.label = '暂无作品'});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Text(
      label,
      style: TextStyle(color: AppPalette.of(context).inkSecondary),
    ),
  );
}

typedef _TrendSlot = ({
  double left,
  double top,
  double width,
  double height,
  int depth,
});

class _TrendCarousel extends StatefulWidget {
  const _TrendCarousel({required this.books, required this.active, super.key});

  final List<PlatformBook> books;
  final bool active;

  @override
  State<_TrendCarousel> createState() => _TrendCarouselState();
}

class _TrendCarouselState extends State<_TrendCarousel>
    with SingleTickerProviderStateMixin {
  double _mix(double start, double end, double progress) =>
      start + (end - start) * progress;
  static const _interval = Duration(seconds: 3);
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 285,
    damping: 34,
  );

  late final AnimationController _position;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  int _index = 0;
  bool _dragging = false;
  double _dragStartPage = 0;
  bool _reduceMotion = false;
  bool _routeIsCurrent = false;
  bool _foreground = false;
  final _pointers = <int>{};

  @override
  void initState() {
    super.initState();
    _position = AnimationController.unbounded(vsync: this)
      ..addListener(_updateSelection);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        _scheduleAutoplay();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    _scheduleAutoplay();
  }

  @override
  void didUpdateWidget(covariant _TrendCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.books, widget.books)) {
      final previouslySelected = oldWidget.books[_index].id;
      final index = widget.books.indexWhere(
        (book) => book.id == previouslySelected,
      );
      // Stay on the same book when a refresh changes its position in the list.
      if (index != _index || oldWidget.books.length != widget.books.length) {
        _index = math.max(0, index);
        _position.value = _index.toDouble();
      }
    }
    if (oldWidget.active != widget.active ||
        !identical(oldWidget.books, widget.books)) {
      _scheduleAutoplay();
    }
  }

  int _wrappedIndex(int index) =>
      (index % widget.books.length + widget.books.length) % widget.books.length;

  void _updateSelection() {
    final index = _wrappedIndex(_position.value.round());
    if (_index != index) setState(() => _index = index);
  }

  void _scheduleAutoplay() {
    _timer?.cancel();
    if (widget.books.length < 2 ||
        !widget.active ||
        !_foreground ||
        !_routeIsCurrent ||
        _reduceMotion ||
        _dragging ||
        _pointers.isNotEmpty) {
      return;
    }
    _timer = Timer(_interval, () {
      _settle(_position.value.round() + 1);
      _scheduleAutoplay();
    });
  }

  void _settle(int target, {double velocity = 0}) {
    if (_reduceMotion || (_position.value == target && velocity == 0)) {
      _position.value = target.toDouble();
      return;
    }
    _position.animateWith(
      ScrollSpringSimulation(
        _spring,
        _position.value,
        target.toDouble(),
        velocity,
      ),
    );
  }

  void _finishDrag(double velocity) {
    _dragging = false;
    final page = _position.value;
    final projected = page + (velocity * 0.12).clamp(-0.65, 0.65);
    var target = projected.round();
    if (widget.books.length > 1) {
      final movement = (target - _dragStartPage.round()).clamp(-1, 1);
      target = _dragStartPage.round() + movement;
    } else {
      target = 0;
    }
    _settle(target, velocity: velocity.clamp(-8.0, 8.0));
    _scheduleAutoplay();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    _position.dispose();
    super.dispose();
  }

  List<_TrendSlot> _slotsFor(int count, double width) {
    final factor = math.min(width / 368, 1.0);
    const center = (
      left: 133.0,
      top: 0.0,
      width: 103.0,
      height: 134.0,
      depth: 3,
    );
    const left = (left: 56.0, top: 10.0, width: 87.0, height: 113.0, depth: 2);
    const right = (
      left: 226.0,
      top: 10.0,
      width: 87.0,
      height: 113.0,
      depth: 2,
    );
    const farLeft = (left: 0.0, top: 17.0, width: 76.0, height: 99.0, depth: 1);
    const farRight = (
      left: 292.0,
      top: 17.0,
      width: 76.0,
      height: 99.0,
      depth: 1,
    );
    final slots = switch (count) {
      1 => [center],
      2 => [center, right],
      3 => [center, right, left],
      4 => [center, right, farRight, left],
      _ => [center, right, farRight, farLeft, left],
    };
    return [
      for (final slot in slots)
        (
          left: slot.left * factor,
          top: slot.top * factor,
          width: slot.width * factor,
          height: slot.height * factor,
          depth: slot.depth,
        ),
    ];
  }

  Widget _coverStack(double width) {
    final slots = _slotsFor(widget.books.length, width);
    final canSwipe = widget.books.length > 1;
    final dragExtent = width * 0.22;
    return Listener(
      onPointerDown: (event) {
        _pointers.add(event.pointer);
        _timer?.cancel();
      },
      onPointerUp: (event) {
        _pointers.remove(event.pointer);
        _scheduleAutoplay();
      },
      onPointerCancel: (event) {
        _pointers.remove(event.pointer);
        _scheduleAutoplay();
      },
      child: GestureDetector(
        key: const ValueKey('home-trend-carousel'),
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: canSwipe
            ? (_) {
                _dragging = true;
                _dragStartPage = _position.value;
                _position.stop();
                _timer?.cancel();
              }
            : null,
        onHorizontalDragUpdate: canSwipe
            ? (details) {
                final page = _position.value - details.delta.dx / dragExtent;
                _position.value = page.clamp(
                  _dragStartPage - 1.1,
                  _dragStartPage + 1.1,
                );
              }
            : null,
        onHorizontalDragEnd: canSwipe
            ? (details) =>
                  _finishDrag(-details.velocity.pixelsPerSecond.dx / dragExtent)
            : null,
        onHorizontalDragCancel: canSwipe ? () => _finishDrag(0) : null,
        child: SizedBox(
          width: width,
          height: 134 * math.min(width / 368, 1.0),
          child: AnimatedBuilder(
            animation: _position,
            builder: (context, _) {
              final page = _position.value;
              final firstPage = page.floor();
              final progress = page - firstPage;
              final currentIndex = _wrappedIndex(firstPage);
              final nextIndex = _wrappedIndex(firstPage + 1);
              final visibleBooks = <int>{
                for (var i = 0; i < slots.length; i++)
                  _wrappedIndex(currentIndex + i),
                for (var i = 0; i < slots.length; i++)
                  _wrappedIndex(nextIndex + i),
              }.toList();
              visibleBooks.sort((a, b) {
                final aOld =
                    (a - currentIndex + widget.books.length) %
                    widget.books.length;
                final bOld =
                    (b - currentIndex + widget.books.length) %
                    widget.books.length;
                final aNew =
                    (a - nextIndex + widget.books.length) % widget.books.length;
                final bNew =
                    (b - nextIndex + widget.books.length) % widget.books.length;
                final aDepth =
                    ((aOld < slots.length ? slots[aOld].depth : 0) *
                        (1 - progress)) +
                    ((aNew < slots.length ? slots[aNew].depth : 0) * progress);
                final bDepth =
                    ((bOld < slots.length ? slots[bOld].depth : 0) *
                        (1 - progress)) +
                    ((bNew < slots.length ? slots[bNew].depth : 0) * progress);
                return aDepth.compareTo(bDepth);
              });
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final bookIndex in visibleBooks)
                    _coverAt(
                      bookIndex,
                      currentIndex,
                      nextIndex,
                      progress,
                      slots,
                      width,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _coverAt(
    int bookIndex,
    int currentIndex,
    int nextIndex,
    double progress,
    List<_TrendSlot> slots,
    double width,
  ) {
    final count = widget.books.length;
    final currentSlot = (bookIndex - currentIndex + count) % count;
    final nextSlot = (bookIndex - nextIndex + count) % count;
    final isCurrent = currentSlot < slots.length;
    final isNext = nextSlot < slots.length;
    final from = slots[isCurrent ? currentSlot : nextSlot];
    final to = slots[isNext ? nextSlot : currentSlot];
    final left = _mix(from.left, to.left, progress);
    final top = _mix(from.top, to.top, progress);
    final coverWidth = _mix(from.width, to.width, progress);
    final coverHeight = _mix(from.height, to.height, progress);
    final opacity =
        ((isCurrent ? 1.0 - progress : 0.0) + (isNext ? progress : 0.0)).clamp(
          0.0,
          1.0,
        );
    final book = widget.books[bookIndex];
    return Positioned(
      key: ValueKey(book.id),
      left: left,
      top: top,
      child: IgnorePointer(
        ignoring: opacity < 0.5,
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Pressable(
            scale: 0.98,
            haptic: false,
            onTap: () => openPlatformBookDetail(context, book.id),
            child: Semantics(
              label: book.title,
              button: true,
              child: PicWidget(
                book.cover,
                width: coverWidth,
                height: coverHeight,
                radius: 4,
                cacheWidth: (103 * MediaQuery.devicePixelRatioOf(context))
                    .round(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final active = widget.books[_index];
    return Column(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 368),
            child: LayoutBuilder(
              builder: (_, constraints) => _coverStack(constraints.maxWidth),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
          child: Column(
            children: [
              Pressable(
                onTap: () => openPlatformBookDetail(context, active.id),
                haptic: false,
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (active.category.isNotEmpty)
                        TextSpan(
                          text: '[${active.category}] ',
                          style: TextStyle(color: p.accent),
                        ),
                      TextSpan(text: active.title),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: p.ink,
                  ),
                ),
              ),
              if (active.author.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    active.author,
                    style: TextStyle(color: p.inkSecondary, fontSize: 12),
                  ),
                ),
              if (active.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    active.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.inkSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _EditorialLayout { editor, stacked, serial, potential }

class _EditorialShelf extends StatelessWidget {
  const _EditorialShelf({
    required this.title,
    required this.books,
    required this.layout,
  });

  final String title;
  final List<PlatformBook> books;
  final _EditorialLayout layout;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final stacked =
        layout == _EditorialLayout.stacked ||
        layout == _EditorialLayout.potential;
    final grouped =
        layout == _EditorialLayout.serial ||
        layout == _EditorialLayout.potential;
    final textGrowth = math.max(
      0.0,
      MediaQuery.textScalerOf(context).scale(13) - 13,
    );
    final (width, cardHeight) = switch (layout) {
      _EditorialLayout.editor => (216.0, 154 + textGrowth * 6),
      _EditorialLayout.stacked ||
      _EditorialLayout.potential => (208.0, 106 + textGrowth * 5),
      _EditorialLayout.serial => (98.0, 211 + textGrowth * 5),
    };
    const rowGap = 8.0;
    final list = SizedBox(
      height:
          (stacked ? 2 * cardHeight + rowGap : cardHeight) + (grouped ? 20 : 6),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: grouped
            ? const EdgeInsets.all(10)
            : const EdgeInsets.fromLTRB(12, 0, 12, 6),
        itemCount: stacked ? (books.length + 1) ~/ 2 : books.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final first = stacked ? index * 2 : index;
          return SizedBox(
            width: width,
            child: stacked
                ? Column(
                    children: [
                      SizedBox(
                        height: cardHeight,
                        child: _EditorialBook(
                          book: books[first],
                          layout: layout,
                        ),
                      ),
                      if (first + 1 < books.length) ...[
                        const SizedBox(height: rowGap),
                        SizedBox(
                          height: cardHeight,
                          child: _EditorialBook(
                            book: books[first + 1],
                            layout: layout,
                          ),
                        ),
                      ],
                    ],
                  )
                : _EditorialBook(book: books[first], layout: layout),
          );
        },
      ),
    );
    return _WapSection(
      title: title,
      child: books.isEmpty
          ? const _EmptyShelf()
          : grouped
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                child: ColoredBox(
                  color: Color.lerp(p.sheet, p.fill, 0.76)!,
                  child: list,
                ),
              ),
            )
          : list,
    );
  }
}

class _EditorialBook extends StatelessWidget {
  const _EditorialBook({required this.book, required this.layout});

  final PlatformBook book;
  final _EditorialLayout layout;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final serial = layout == _EditorialLayout.serial;
    final editor = layout == _EditorialLayout.editor;
    final coverWidth = serial ? 98.0 : (editor ? 66.0 : 60.0);
    final cover = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        boxShadow: p.coverShadow,
      ),
      child: PicWidget(
        book.cover,
        width: coverWidth,
        height: coverWidth / AppDimens.coverAspect,
        radius: 5,
      ),
    );
    final title = Text(
      book.title,
      maxLines: serial ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13,
        color: p.ink,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
    );
    final author = Text(
      book.author,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11, height: 1.3, color: p.inkSecondary),
    );
    final description = Text(
      book.description,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11, height: 1.35, color: p.inkSecondary),
    );
    final child = switch (layout) {
      _EditorialLayout.editor => Stack(
        children: [
          Positioned.fill(
            top: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color.lerp(p.sheet, p.fill, 0.28),
                borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                border: Border.all(color: p.hairline),
                boxShadow: p.cardShadow,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cover,
                    const SizedBox(width: 9),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            if (book.author.isNotEmpty) author,
                            if (book.category.isNotEmpty ||
                                book.state.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        book.category,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: p.inkSecondary,
                                        ),
                                      ),
                                    ),
                                    if (book.state.isNotEmpty)
                                      Container(
                                        margin:
                                            const EdgeInsetsDirectional.only(
                                              start: 4,
                                            ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        constraints: const BoxConstraints(
                                          maxWidth: 65,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.accentSoft,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          book.state,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: p.accent,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (book.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Flexible(child: description),
                ],
              ],
            ),
          ),
        ],
      ),
      _EditorialLayout.serial => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cover,
          const SizedBox(height: 6),
          title,
          if (book.description.isNotEmpty) ...[
            const SizedBox(height: 3),
            Flexible(child: description),
          ],
        ],
      ),
      _EditorialLayout.stacked || _EditorialLayout.potential => DecoratedBox(
        decoration: BoxDecoration(
          color: layout == _EditorialLayout.stacked ? p.fill : p.sheet,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    if (book.author.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      author,
                    ],
                    if (book.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Flexible(child: description),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    };
    return Pressable(
      haptic: false,
      onTap: () => openPlatformBookDetail(context, book.id),
      child: child,
    );
  }
}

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

String _shortTime(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(parsed.month)}-${two(parsed.day)}';
}

void openRankPage(
  BuildContext context,
  String type,
  String title, {
  String channel = '',
  String period = 'week',
  bool signedOnly = false,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlatformRankPage(
        title: title,
        initialType: type,
        initialPeriod: period,
        channel: channel,
        signedOnly: signedOnly,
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
        loadPage: (page) =>
            PlatformApi.instance.books(sort: 'update', page: page),
      ),
    ),
  );
}

void _openDirectory(BuildContext context, String channel) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CategoryPage(initialChannel: channel),
    ),
  );
}
