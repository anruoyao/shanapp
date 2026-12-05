import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/route/routes.dart';
import 'package:book/widgets/pressable.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// 分类页：对齐 WAP 的左侧频道栏 + 右侧筛选与书单。
class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key});

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  final PlatformApi _api = PlatformApi.instance;
  final ScrollController _scroll = ScrollController();

  List<PlatformCategory> _categories = [];
  int _categoryId = 0;
  String _sort = 'hot';
  String _state = 'all';

  final List<PlatformBook> _books = [];
  int _page = 1;
  bool _loading = false;
  bool _noMore = false;
  bool _loadingCategories = true;
  String? _error;
  String? _categoryError;

  /// 切换分类 / 筛选时丢弃旧请求结果。
  int _gen = 0;

  static const _sorts = [
    ('hot', '人气'),
    ('update', '更新'),
    ('new', '新书'),
    ('words', '字数'),
  ];
  static const _states = [
    ('all', '全部'),
    ('serial', '连载'),
    ('finished', '完结'),
  ];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _bootstrap();
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loadingCategories = true;
      _categoryError = null;
    });
    try {
      final list = await _api.categories();
      if (!mounted) return;
      setState(() {
        _categories = list;
        _categoryId = list.isEmpty ? 0 : list.first.id;
        _loadingCategories = false;
      });
      if (_categoryId != 0) await _reload();
    } on PlatformApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCategories = false;
        _categoryError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCategories = false;
        _categoryError = '加载分类失败：$e';
      });
    }
  }

  Future<void> _reload() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
      _books.clear();
      _page = 1;
      _noMore = false;
    });
    try {
      final result = await _api.books(
        categoryId: _categoryId,
        sort: _sort,
        state: _state,
        page: 1,
      );
      if (!mounted || gen != _gen) return;
      setState(() {
        _books.addAll(result.list);
        _page = 2;
        _noMore = result.list.isEmpty || result.page >= result.pages;
        _loading = false;
      });
    } on PlatformApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _noMore = true;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _noMore = true;
        _error = '加载失败：$e';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _noMore) return;
    final gen = _gen;
    setState(() => _loading = true);
    try {
      final result = await _api.books(
        categoryId: _categoryId,
        sort: _sort,
        state: _state,
        page: _page,
      );
      if (!mounted || gen != _gen) return;
      setState(() {
        _books.addAll(result.list);
        _page += 1;
        _noMore = result.list.isEmpty || result.page >= result.pages;
        _loading = false;
      });
    } on PlatformApiException {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _noMore = true;
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _noMore = true;
      });
    }
  }

  void _selectCategory(PlatformCategory category) {
    if (category.id == _categoryId) return;
    setState(() => _categoryId = category.id);
    _reload();
  }

  void _selectSort(String sort) {
    if (sort == _sort) return;
    setState(() => _sort = sort);
    _reload();
  }

  void _selectState(String state) {
    if (state == _state) return;
    setState(() => _state = state);
    _reload();
  }

  PlatformCategory? get _activeCategory {
    for (final category in _categories) {
      if (category.id == _categoryId) return category;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: const Text('分类'),
        actions: [
          IconButton(
            tooltip: '搜索',
            icon: const Icon(CupertinoIcons.search, size: 21),
            onPressed: () => Routes.navigateTo(context, Routes.search, params: {
              'type': 'book',
              'name': '',
            }),
          ),
        ],
      ),
      body: _loadingCategories
          ? Center(
              child: CupertinoActivityIndicator(radius: 14, color: p.accent),
            )
          : _categoryError != null
          ? _CategoryError(message: _categoryError!, onRetry: _bootstrap)
          : Row(
              children: [
                _CategoryRail(
                  categories: _categories,
                  activeId: _categoryId,
                  palette: p,
                  onSelected: _selectCategory,
                ),
                Expanded(
                  child: Column(
                    children: [
                      _CategoryHeader(category: _activeCategory, palette: p),
                      _FilterBar(
                        sort: _sort,
                        state: _state,
                        palette: p,
                        onSort: _selectSort,
                        onState: _selectState,
                      ),
                      Expanded(child: _buildBookList(p)),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildBookList(AppPalette p) {
    if (_loading && _books.isEmpty) {
      return Center(
        child: CupertinoActivityIndicator(radius: 14, color: p.accent),
      );
    }
    if (_books.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Center(
            child: Text(
              _error ?? '该分类暂无作品',
              style: TextStyle(fontSize: 13, color: p.inkSecondary),
            ),
          ),
          if (_error != null)
            Center(
              child: TextButton(
                onPressed: _reload,
                child: const Text('重试'),
              ),
            ),
        ],
      );
    }
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemExtent: 106,
      itemCount: _books.length + (_loading || _noMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _books.length) {
          return Center(
            child: _loading
                ? const CupertinoActivityIndicator()
                : Text(
                    '没有更多了',
                    style: TextStyle(
                      fontSize: 11,
                      color: p.inkTertiary,
                    ),
                  ),
          );
        }
        final book = _books[index];
        return Container(
          color: p.sheet,
          child: Column(
            children: [
              Expanded(
                child: _CategoryBookRow(
                  book: book,
                  palette: p,
                  onTap: () => openPlatformBookDetail(context, book.id),
                ),
              ),
              Divider(height: 0.5, thickness: 0.5, color: p.hairline),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Left category rail
// ---------------------------------------------------------------------------

class _CategoryRail extends StatelessWidget {
  const _CategoryRail({
    required this.categories,
    required this.activeId,
    required this.palette,
    required this.onSelected,
  });

  final List<PlatformCategory> categories;
  final int activeId;
  final AppPalette palette;
  final ValueChanged<PlatformCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      width: 88,
      color: p.dark ? p.canvas : const Color(0xFFF6F7F9),
      child: ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: categories.length,
        itemBuilder: (context, index) {
          final category = categories[index];
          final selected = category.id == activeId;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelected(category),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 52,
              decoration: BoxDecoration(
                color: selected ? p.sheet : Colors.transparent,
              ),
              alignment: Alignment.center,
              child: Text(
                category.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? p.sectionAccent : p.inkSecondary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Right header + filters
// ---------------------------------------------------------------------------

class _CategoryHeader extends StatelessWidget {
  const _CategoryHeader({required this.category, required this.palette});

  final PlatformCategory? category;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Row(
        children: [
          Text(
            category?.name ?? '全部',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const Spacer(),
          if ((category?.bookCount ?? 0) > 0)
            Text(
              '共 ${category!.bookCount} 本',
              style: TextStyle(fontSize: 11, color: p.inkTertiary),
            ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.sort,
    required this.state,
    required this.palette,
    required this.onSort,
    required this.onState,
  });

  final String sort;
  final String state;
  final AppPalette palette;
  final ValueChanged<String> onSort;
  final ValueChanged<String> onState;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FilterRow(
            label: '排序',
            options: _CategoryPageState._sorts,
            active: sort,
            palette: p,
            onSelected: onSort,
          ),
          const SizedBox(height: 6),
          _FilterRow(
            label: '状态',
            options: _CategoryPageState._states,
            active: state,
            palette: p,
            onSelected: onState,
          ),
        ],
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.label,
    required this.options,
    required this.active,
    required this.palette,
    required this.onSelected,
  });

  final String label;
  final List<(String, String)> options;
  final String active;
  final AppPalette palette;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(
            label,
            style: TextStyle(fontSize: 11, color: p.inkTertiary),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final option in options)
                GestureDetector(
                  onTap: () => onSelected(option.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: option.$1 == active ? p.accentSoft : p.fill,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      option.$2,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: option.$1 == active
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: option.$1 == active
                            ? p.accent
                            : p.inkSecondary,
                      ),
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

// ---------------------------------------------------------------------------
// Compact book row
// ---------------------------------------------------------------------------

class _CategoryBookRow extends StatelessWidget {
  const _CategoryBookRow({
    required this.book,
    required this.palette,
    required this.onTap,
  });

  final PlatformBook book;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final meta = [
      book.author,
      if (book.state.isNotEmpty) book.state,
      if (book.words > 0) '${(book.words / 10000).toStringAsFixed(1)}万字',
    ].where((value) => value.isNotEmpty).join(' · ');
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      haptic: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: PicWidget(book.cover, width: 56, height: 74),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: p.inkSecondary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    book.description.isEmpty ? '暂无简介' : book.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: p.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
            if (book.subscribeCount > 0) ...[
              const SizedBox(width: 6),
              Text(
                '${(book.subscribeCount / 10000).toStringAsFixed(1)}万收藏',
                style: TextStyle(fontSize: 10, color: p.inkTertiary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryError extends StatelessWidget {
  const _CategoryError({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ListView(
      children: [
        const SizedBox(height: 140),
        Icon(CupertinoIcons.wifi_slash, size: 40, color: p.inkTertiary),
        const SizedBox(height: 10),
        Center(
          child: Text(
            message,
            style: TextStyle(fontSize: 13, color: p.inkSecondary),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: onRetry,
            child: const Text('重新加载'),
          ),
        ),
      ],
    );
  }
}
