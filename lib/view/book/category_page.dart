import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/view/book/platform_book_list_page.dart';
import 'package:book/view/book/platform_rank_page.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

/// WAP 分类目录：左侧频道，右侧分类封面与作品数。
class CategoryPage extends StatefulWidget {
  const CategoryPage({this.initialChannel, this.api, super.key});

  final String? initialChannel;
  final PlatformApi? api;

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  late final PlatformApi _api = widget.api ?? PlatformApi.instance;
  late String _channel =
      (widget.initialChannel ?? PlatformConfig.appChannel) == 'girl'
      ? 'girl'
      : 'boy';
  late Future<List<PlatformCategory>> _categories = _api.categories(
    channel: _channel,
  );

  void _switchChannel(String channel) {
    if (channel == _channel) return;
    setState(() {
      _channel = channel;
      _categories = _api.categories(channel: channel);
    });
    unawaited(PlatformConfig.setAppChannel(channel));
  }

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('categories', _directoryScreen(context));

  Widget _directoryScreen(BuildContext context) {
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.sheet,
      appBar: AppBar(backgroundColor: p.sheet, title: const Text('分类')),
      body: SafeArea(
        top: false,
        child: Row(
          children: [
            Container(
              width: 84,
              decoration: BoxDecoration(
                border: Border(right: BorderSide(color: p.hairline)),
              ),
              child: ListView(
                children: [
                  for (final (channel, label) in [
                    ('boy', '男生'),
                    ('girl', '女生'),
                  ])
                    TextButton(
                      onPressed: () => _switchChannel(channel),
                      style: TextButton.styleFrom(
                        foregroundColor: channel == _channel ? p.accent : p.ink,
                        minimumSize: const Size.fromHeight(49),
                      ),
                      child: Text(label),
                    ),
                  TextButton(
                    onPressed: () =>
                        _openCategoryRank(context, _api, channel: _channel),
                    style: TextButton.styleFrom(
                      foregroundColor: p.ink,
                      minimumSize: const Size.fromHeight(49),
                    ),
                    child: const Text('荣誉殿堂'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: _categories,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return _CategoryLoadError(
                      error: snapshot.error!,
                      onRetry: () => setState(
                        () => _categories = _api.categories(channel: _channel),
                      ),
                    );
                  }
                  final items = snapshot.requireData
                      .where((item) => item.channel == _channel)
                      .toList();
                  return _directory(items, p);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _directory(List<PlatformCategory> items, AppPalette p) {
    final total = items.fold(0, (sum, item) => sum + item.bookCount);
    final number = NumberFormat.decimalPattern('zh_CN');
    return CustomScrollView(
      key: PageStorageKey('category-directory-$_channel'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
            child: Text(
              '共${number.format(total)}部',
              style: TextStyle(color: p.inkSecondary, fontSize: 12),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: MediaQuery.sizeOf(context).width >= 500 ? 3 : 2,
              mainAxisExtent: 56,
              mainAxisSpacing: 12,
              crossAxisSpacing: 10,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        _CategoryStorePage(category: item, api: _api),
                  ),
                ),
                child: _SmallCoverTile(
                  cover: item.cover,
                  title: item.name,
                  caption: '${number.format(item.bookCount)}部',
                  coverWidth: 36,
                ),
              );
            },
          ),
        ),
        if (total == 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text('这个频道暂无作品', style: TextStyle(color: p.inkSecondary)),
            ),
          ),
      ],
    );
  }
}

class _CategoryStorePage extends StatefulWidget {
  const _CategoryStorePage({required this.category, required this.api});

  final PlatformCategory category;
  final PlatformApi api;

  @override
  State<_CategoryStorePage> createState() => _CategoryStorePageState();
}

class _CategoryStorePageState extends State<_CategoryStorePage> {
  late Future<PlatformCategoryStore> _store = widget.api.categoryStore(
    widget.category.id,
    channel: widget.category.channel,
  );

  static const _sections = [
    ('hot', '热门推荐', 4),
    ('serial', '连载推荐', 3),
    ('editor', '编辑推荐', 3),
    ('new', '新书入库', 3),
  ];

  void _openWorks({String state = 'all'}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryWorksPage(
          categoryId: widget.category.id,
          categoryName: widget.category.name,
          initialState: state,
          channel: widget.category.channel,
          api: widget.api,
        ),
      ),
    );
  }

  Future<void> _openDiscussion() async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse('https://shbook.top/wap/?pbcode/ping/'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // 设备可能没有可处理该链接的应用。
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('暂时无法打开讨论区')));
    }
  }

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('category/store', _storeScreen(context));

  Widget _storeScreen(BuildContext context) {
    final p = AppPalette.of(context);
    final shortcuts = <(String, IconData, Color, VoidCallback)>[
      ('全部', Icons.library_books_rounded, const Color(0xFF9370E8), _openWorks),
      (
        '排行',
        Icons.bar_chart_rounded,
        const Color(0xFF9370E8),
        () => _openCategoryRank(
          context,
          widget.api,
          category: widget.category,
          channel: widget.category.channel,
        ),
      ),
      (
        '完本',
        Icons.bookmark_rounded,
        const Color(0xFF52AFA8),
        () => _openWorks(state: 'finished'),
      ),
      ('讨论', Icons.forum_rounded, const Color(0xFFDC905F), _openDiscussion),
    ];
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: Text(widget.category.name),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder(
          future: _store,
          builder: (context, snapshot) => ListView(
            padding: const EdgeInsets.all(8),
            children: [
              _StorePanel(
                child: Row(
                  children: [
                    for (final (label, icon, tint, onTap) in shortcuts)
                      Expanded(
                        child: InkWell(
                          onTap: onTap,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              children: [
                                Icon(icon, color: tint, size: 26),
                                const SizedBox(height: 4),
                                Text(
                                  label,
                                  style: TextStyle(color: p.inkSecondary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (snapshot.connectionState != ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                _CategoryLoadError(
                  error: snapshot.error!,
                  onRetry: () => setState(
                    () => _store = widget.api.categoryStore(
                      widget.category.id,
                      channel: widget.category.channel,
                    ),
                  ),
                )
              else
                for (final (key, title, limit) in _sections)
                  _categoryShelf(
                    title: title,
                    books: snapshot.requireData.shelves[key] ?? const [],
                    preview: limit,
                    featured: key == 'hot',
                    palette: p,
                  ),
              TextButton(
                onPressed: _openWorks,
                child: const Text('查看本分类全部作品 ›'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryShelf({
    required String title,
    required List<PlatformBook> books,
    required int preview,
    required bool featured,
    required AppPalette palette,
  }) {
    final visible = books.take(preview).toList();
    return _StorePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      color: palette.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PlatformBookListPage(
                        title: title,
                        loadPage: (_) async => PlatformBookPage(list: books),
                      ),
                    ),
                  ),
                  child: Text('更多', semanticsLabel: '更多$title'),
                ),
              ],
            ),
          ),
          if (books.isEmpty)
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('暂无推荐，先逛逛', style: TextStyle(color: palette.inkSecondary)),
                TextButton(onPressed: _openWorks, child: const Text('全部作品')),
              ],
            )
          else if (featured)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  for (var i = 0; i < visible.length; i += 2)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                      child: Row(
                        children: [
                          Expanded(child: _featuredBook(visible[i])),
                          const SizedBox(width: 12),
                          Expanded(
                            child: i + 1 < visible.length
                                ? _featuredBook(visible[i + 1])
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            )
          else
            for (final book in visible) ...[
              Divider(height: 1, color: palette.hairline),
              PlatformBookListRow(book: book),
            ],
        ],
      ),
    );
  }

  Widget _featuredBook(PlatformBook book) => InkWell(
    onTap: () => openPlatformBookDetail(context, book.id),
    child: _SmallCoverTile(
      cover: book.cover,
      title: book.title,
      caption: book.category,
      coverWidth: 48,
    ),
  );
}

class CategoryWorksPage extends StatefulWidget {
  const CategoryWorksPage({
    required this.categoryId,
    required this.categoryName,
    this.initialState = 'all',
    this.channel,
    this.api,
    super.key,
  });

  final int categoryId;
  final String categoryName;
  final String initialState;
  final String? channel;
  final PlatformApi? api;

  @override
  State<CategoryWorksPage> createState() => _CategoryWorksPageState();
}

class _CategoryWorksPageState extends State<CategoryWorksPage> {
  static const _sorts = [
    ('update', '最近更新'),
    ('hot', '人气最高'),
    ('new', '最新入库'),
    ('words', '字数最多'),
  ];
  static const _states = [('all', '全部'), ('serial', '连载'), ('finished', '完本')];

  String _sort = 'update';
  late String _state = widget.initialState;

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('books', _worksScreen(context));

  Widget _worksScreen(BuildContext context) {
    final p = AppPalette.of(context);
    final sort = _sort;
    final state = _state;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: Text(widget.categoryName),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _CategoryFilter(
              label: '排序',
              options: _sorts,
              selected: sort,
              onChange: (value) => setState(() => _sort = value),
            ),
            _CategoryFilter(
              label: '状态',
              options: _states,
              selected: state,
              onChange: (value) => setState(() => _state = value),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: PlatformBookList(
                key: ValueKey((widget.categoryId, sort, state)),
                showTotal: true,
                loadPage: (page) => (widget.api ?? PlatformApi.instance).books(
                  categoryId: widget.categoryId,
                  sort: sort,
                  state: state,
                  page: page,
                  channel: widget.channel,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryFilter extends StatelessWidget {
  const _CategoryFilter({
    required this.label,
    required this.options,
    required this.selected,
    required this.onChange,
  });

  final String label;
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ColoredBox(
      color: p.sheet,
      child: SizedBox(
        height: 42,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            Center(
              child: Text(
                label,
                style: TextStyle(fontSize: 12, color: p.inkSecondary),
              ),
            ),
            const SizedBox(width: 8),
            for (final (value, text) in options)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Semantics(
                  selected: selected == value,
                  child: TextButton(
                    onPressed: () => onChange(value),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      foregroundColor: selected == value ? p.accent : p.ink,
                    ),
                    child: Text(text, style: const TextStyle(fontSize: 12)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StorePanel extends StatelessWidget {
  const _StorePanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AppPalette.of(context).sheet,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

class _SmallCoverTile extends StatelessWidget {
  const _SmallCoverTile({
    required this.cover,
    required this.title,
    required this.caption,
    required this.coverWidth,
  });

  final String cover;
  final String title;
  final String caption;
  final double coverWidth;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(
      children: [
        PicWidget(
          cover,
          width: coverWidth,
          height: coverWidth * 1.35,
          radius: 3,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.ink),
              ),
              if (caption.isNotEmpty)
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: p.inkSecondary),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryLoadError extends StatelessWidget {
  const _CategoryLoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            error is PlatformApiException
                ? (error as PlatformApiException).message
                : '加载分类失败',
            textAlign: TextAlign.center,
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    ),
  );
}

void _openCategoryRank(
  BuildContext context,
  PlatformApi api, {
  PlatformCategory? category,
  String? channel,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlatformRankPage(
        title: category == null ? '荣誉殿堂' : '${category.name}排行',
        categoryId: category?.id ?? 0,
        channel: channel ?? category?.channel ?? PlatformConfig.appChannel,
        api: api,
      ),
    ),
  );
}
