import 'dart:convert';

import 'package:book/common/app_colors.dart';
import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/route/routes.dart';
import 'package:book/widgets/pressable.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remixicon/remixicon.dart';

/// 章节列表：沿用 WAP 目录页的扁平白底信息流 —— 红色标题条、章节列表、
/// hairline 分隔与「倒序 / 正序」切换；在此基础上补充章节搜索、网格 / 列表
/// 视图切换、当前阅读章节高亮与一键定位。
class ChapterListPage extends StatefulWidget {
  const ChapterListPage(this.info, {super.key, this.api});

  final BookInfo info;
  final PlatformApi? api;

  @override
  State<ChapterListPage> createState() => _ChapterListPageState();
}

class _ChapterListPageState extends State<ChapterListPage> {
  static const int _columns = 3;
  static const double _gridRowExtent = 44;
  static const double _listRowExtent = 52;

  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _headerKey = GlobalKey();
  final _currentKey = GlobalKey();

  late final Book _book = widget.info.toBook();

  List<PlatformChapter> _chapters = const [];
  bool _loading = true;
  String? _error;
  bool _descending = false;
  bool _grid = false;
  String _query = '';
  int _currentIndex = -1;

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      final value = _search.text.trim();
      if (value == _query) return;
      setState(() => _query = value);
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final bookId = PlatformConfig.bookIdOf(
      _book.bookUrl.trim().isNotEmpty ? _book.bookUrl : _book.id,
    );
    if (bookId == null) {
      setState(() {
        _error = '平台书籍缺少有效 ID';
        _loading = false;
      });
      return;
    }
    try {
      final chapters = await (widget.api ?? PlatformApi.instance).allChapters(
        bookId,
      );
      if (!mounted) return;
      setState(() {
        _chapters = chapters;
        _currentIndex = -1;
        _loading = false;
      });
      await _refreshCurrentIndex();
    } on PlatformApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '获取目录失败：$e';
        _loading = false;
      });
    }
  }

  Future<void> _refreshCurrentIndex() async {
    final chapters = _chapters;
    final account = PlatformSession.account;
    final current = await _resolveCurrentIndex(chapters);
    if (!mounted ||
        !identical(_chapters, chapters) ||
        PlatformSession.account != account ||
        current == _currentIndex) {
      return;
    }
    setState(() => _currentIndex = current);
  }

  /// 当前阅读位置对应的章节序号；目录为空或进度失效时返回 -1。
  Future<int> _resolveCurrentIndex(List<PlatformChapter> chapters) async {
    if (chapters.isEmpty) return -1;
    final account = PlatformSession.account;
    if (account != null) {
      final progress = await PlatformReaderProgressStore.refreshAccountProgress(
        _book.id,
        api: widget.api,
      );
      if (progress == null || progress.chapterId == 0) return -1;
      return chapters.indexWhere((chapter) => chapter.id == progress.chapterId);
    }
    var index = -1;
    try {
      final local = await BookRepository.instance.getById(_book.id) ?? _book;
      if (local.hasReadingProgress) index = local.chapterIndex;
    } on Object {
      // 优先显示仍可读取的本机锚点。
    }
    try {
      final data = SpUtil.getObject(
        PlatformReaderProgressStore.keyFor(_book.id),
      );
      if (data?['isTitlePage'] == true) return -1;
      final savedId = data?['chapterId'];
      if (savedId is String) {
        final mapped = chapters.indexWhere(
          (c) => PlatformConfig.chapterKey(_book.id, c.id) == savedId,
        );
        if (mapped >= 0) return mapped;
      }
      index = (data?['chapterIndex'] as num?)?.toInt() ?? index;
    } on Object {
      // 进度锚点不可用时退回书架记录的章节序号。
    }
    return index >= 0 && index < chapters.length ? index : -1;
  }

  /// 过滤 + 排序后的可见章节，保留其在完整目录中的序号（阅读页章节索引）。
  List<({int index, PlatformChapter chapter})> get _visible {
    final query = _query.toLowerCase();
    final items = <({int index, PlatformChapter chapter})>[
      for (var i = 0; i < _chapters.length; i++)
        if (query.isEmpty || _chapters[i].title.toLowerCase().contains(query))
          (index: i, chapter: _chapters[i]),
    ];
    return _descending ? items.reversed.toList() : items;
  }

  Future<void> _openChapter(int index) async {
    await Routes.navigateTo(
      context,
      Routes.read,
      params: {'read': jsonEncode(_book), 'index': '$index'},
    );
    if (mounted) await _refreshCurrentIndex();
  }

  void _locateCurrent() {
    if (_currentIndex < 0 || !_scroll.hasClients) return;
    final position = _visible.indexWhere((e) => e.index == _currentIndex);
    if (position < 0) return;
    final header = _headerKey.currentContext?.size?.height ?? 0;
    final perRow = _grid ? _columns : 1;
    final extent = _grid ? _gridRowExtent : _listRowExtent;
    final offset = header + (position ~/ perRow) * extent - 80;
    _scroll.animateTo(
      offset.clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    // 目标单元格构建完成后精确对齐一次。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cell = _currentKey.currentContext;
      if (cell == null || !cell.mounted) return;
      Scrollable.ensureVisible(
        cell,
        alignment: 0.3,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final name = _book.name.trim();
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
                title: name.isEmpty ? '章节列表' : name,
                grid: _grid,
                onToggleView: () => setState(() => _grid = !_grid),
              ),
              Expanded(
                child: Stack(
                  children: [
                    _body(p),
                    if (!_loading && _error == null && _currentIndex >= 0)
                      Positioned(
                        right: 12,
                        bottom: 16 + MediaQuery.paddingOf(context).bottom,
                        child: _LocateButton(palette: p, onTap: _locateCurrent),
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

  Widget _body(AppPalette p) {
    if (_loading) return _Skeleton(palette: p);
    final error = _error;
    if (error != null) {
      return _ErrorView(message: error, onRetry: _load);
    }
    final items = _visible;
    final perRow = _grid ? _columns : 1;
    final rows = (items.length / perRow).ceil();
    return CustomScrollView(
      controller: _scroll,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(child: _header(p, items.length)),
        if (items.isEmpty)
          SliverToBoxAdapter(child: _empty(p))
        else
          SliverList.builder(
            itemCount: rows,
            itemBuilder: (context, row) => _row(p, items, row, perRow),
          ),
        SliverToBoxAdapter(child: _footer(p)),
        SliverToBoxAdapter(
          child: SizedBox(height: 20 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }

  /// WAP `.novel-header`：红色标题条 + 《书名》目录 + 章节数 + 倒序 / 正序。
  Widget _header(AppPalette p, int visibleCount) {
    final name = _book.name.trim();
    final count = _query.isEmpty ? '共${_chapters.length}章' : '匹配$visibleCount章';
    return Container(
      key: _headerKey,
      color: p.sheet,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 2, height: 16, color: p.sectionAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name.isEmpty ? '目录' : '《$name》目录',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, color: p.ink),
                ),
              ),
              const SizedBox(width: 8),
              Text(count, style: TextStyle(fontSize: 14, color: p.inkTertiary)),
              const SizedBox(width: 10),
              Pressable(
                onTap: () => setState(() => _descending = !_descending),
                haptic: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        RemixIcons.arrow_up_down_line,
                        size: 14,
                        color: p.inkTertiary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _descending ? '正序' : '倒序',
                        style: TextStyle(fontSize: 14, color: p.inkTertiary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _searchField(p),
        ],
      ),
    );
  }

  Widget _searchField(AppPalette p) {
    return Container(
      height: AppDimens.searchBarHeight,
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(AppDimens.searchBarHeight / 2),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(RemixIcons.search_line, size: 15, color: p.inkTertiary),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _search,
              style: TextStyle(fontSize: 13.5, height: 1.2, color: p.ink),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜索章节标题',
                hintStyle: TextStyle(fontSize: 13, color: p.inkTertiary),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          if (_query.isNotEmpty)
            Pressable(
              onTap: _search.clear,
              haptic: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icon(
                  RemixIcons.close_line,
                  size: 15,
                  color: p.inkTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 一行 = 网格 3 格或列表 1 格；行底 hairline + 格间竖线与 WAP 一致。
  Widget _row(
    AppPalette p,
    List<({int index, PlatformChapter chapter})> items,
    int row,
    int perRow,
  ) {
    final start = row * perRow;
    return Container(
      decoration: BoxDecoration(
        color: p.sheet,
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SizedBox(
        height: _grid ? _gridRowExtent : _listRowExtent,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var col = 0; col < perRow; col++)
              Expanded(
                child: start + col < items.length
                    ? _cell(p, items[start + col], col == perRow - 1)
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    AppPalette p,
    ({int index, PlatformChapter chapter}) item,
    bool lastColumn,
  ) {
    final isCurrent = item.index == _currentIndex;
    final locked = !item.chapter.isFree && !item.chapter.bought;
    final title = item.chapter.title.trim();
    return Pressable(
      key: isCurrent ? _currentKey : null,
      onTap: () => _openChapter(item.index),
      haptic: false,
      scale: 0.98,
      child: Container(
        decoration: BoxDecoration(
          border: lastColumn
              ? null
              : Border(right: BorderSide(color: p.hairline)),
        ),
        padding: EdgeInsets.symmetric(horizontal: _grid ? 8 : 2),
        alignment: Alignment.center,
        child: _grid
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      title.isEmpty ? '第${item.index + 1}章' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: isCurrent ? p.sectionAccent : p.ink,
                        fontWeight: isCurrent
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (locked) ...[
                    const SizedBox(width: 3),
                    Icon(RemixIcons.lock_line, size: 11, color: p.inkTertiary),
                  ],
                ],
              )
            : Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${item.index + 1}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: p.inkTertiary),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      title.isEmpty ? '第${item.index + 1}章' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: isCurrent ? p.sectionAccent : p.ink,
                        fontWeight: isCurrent
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (locked) ...[
                    const SizedBox(width: 6),
                    Icon(RemixIcons.lock_line, size: 12, color: p.inkTertiary),
                  ],
                  if (item.chapter.updateTime.trim().isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      _shortDate(item.chapter.updateTime),
                      style: TextStyle(fontSize: 11, color: p.inkTertiary),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _empty(AppPalette p) {
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.symmetric(vertical: 40),
      alignment: Alignment.center,
      child: Text(
        _query.isEmpty ? '暂无章节' : '没有找到相关章节',
        style: TextStyle(fontSize: 12, color: p.inkTertiary),
      ),
    );
  }

  Widget _footer(AppPalette p) {
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.symmetric(vertical: 16),
      alignment: Alignment.center,
      child: Text(
        '— 共${_chapters.length}章 —',
        style: TextStyle(fontSize: 12, color: p.inkTertiary),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.palette,
    required this.title,
    required this.grid,
    required this.onToggleView,
  });

  final AppPalette palette;
  final String title;
  final bool grid;
  final VoidCallback onToggleView;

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
              child: Icon(CupertinoIcons.chevron_back, size: 21, color: p.ink),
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
            onTap: onToggleView,
            haptic: false,
            child: SizedBox(
              width: 40,
              height: 44,
              child: Icon(
                grid ? RemixIcons.list_view : RemixIcons.grid_line,
                size: 19,
                color: p.inkSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocateButton extends StatelessWidget {
  const _LocateButton({required this.palette, required this.onTap});

  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.sheet,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: p.cardBorder),
          boxShadow: p.cardShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(RemixIcons.focus_line, size: 15, color: p.accent),
            const SizedBox(width: 5),
            Text('当前章节', style: TextStyle(fontSize: 12, color: p.inkSecondary)),
          ],
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return SkeletonShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        children: [
          Container(
            color: palette.sheet,
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 180, height: 16),
                SizedBox(height: 12),
                SkeletonBox(height: 34, radius: 17),
              ],
            ),
          ),
          Container(
            color: palette.sheet,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                for (var row = 0; row < 9; row++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      children: [
                        for (var col = 0; col < 3; col++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: const SkeletonBox(height: 12),
                            ),
                          ),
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

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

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

String _shortDate(String raw) {
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) return raw.trim();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(parsed.month)}-${two(parsed.day)}';
}
