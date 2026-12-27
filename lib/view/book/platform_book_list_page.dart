import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:book/widgets/pressable.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// 通用平台书单页：榜单、推荐书单与最近更新。
class PlatformBookListPage extends StatelessWidget {
  const PlatformBookListPage({
    required this.title,
    required this.loadPage,
    this.showRank = false,
    super.key,
  });

  final String title;
  final Future<PlatformBookPage> Function(int page) loadPage;
  final bool showRank;

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('books', _listScreen(context));

  Widget _listScreen(BuildContext context) {
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(backgroundColor: p.sheet, title: Text(title)),
      body: SafeArea(
        top: false,
        child: PlatformBookList(loadPage: loadPage, showRank: showRank),
      ),
    );
  }
}

class PlatformBookList extends StatefulWidget {
  const PlatformBookList({
    required this.loadPage,
    this.showRank = false,
    this.showTotal = false,
    super.key,
  });

  final Future<PlatformBookPage> Function(int page) loadPage;
  final bool showRank;
  final bool showTotal;

  @override
  State<PlatformBookList> createState() => _PlatformBookListState();
}

class _PlatformBookListState extends State<PlatformBookList> {
  final _scroll = ScrollController();
  final List<PlatformBook> _books = [];
  int _page = 1;
  int? _total;
  bool _loading = false;
  bool _noMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load(refresh: true);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_error == null &&
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 240) {
      _load();
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    if (!refresh && _noMore) return;
    if (refresh) {
      _page = 1;
      _books.clear();
      _total = null;
      _noMore = false;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.loadPage(_page);
      if (!mounted) return;
      setState(() {
        _total = result.total;
        _noMore =
            result.list.isEmpty ||
            result.page >= result.pages ||
            result.page < _page;
        if (result.page >= _page) _books.addAll(result.list);
        _page += 1;
      });
    } on PlatformApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '加载失败：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Column(
      children: [
        if (widget.showTotal)
          Container(
            color: p.sheet,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Text('全部作品', style: TextStyle(fontSize: 16, color: p.ink)),
                const Spacer(),
                if (_total != null)
                  Text('共$_total部', style: TextStyle(color: p.inkSecondary)),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(refresh: true),
            color: p.accent,
            backgroundColor: p.sheet,
            child: _books.isEmpty ? _emptyView(p) : _listView(p),
          ),
        ),
      ],
    );
  }

  Widget _emptyView(AppPalette p) {
    if (_loading) {
      return Center(
        child: CupertinoActivityIndicator(radius: 14, color: p.accent),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 140),
        Center(
          child: Text(
            _error ?? '暂无内容',
            style: TextStyle(fontSize: 13, color: p.inkSecondary),
          ),
        ),
        if (_error != null)
          Center(
            child: TextButton(
              onPressed: () => _load(refresh: true),
              child: const Text('重试'),
            ),
          ),
      ],
    );
  }

  Widget _listView(AppPalette p) {
    return Container(
      color: p.sheet,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: _books.length + 1,
        itemBuilder: (context, index) {
          if (index == _books.length) {
            return SizedBox(
              height: 56,
              child: Center(
                child: _loading
                    ? const CupertinoActivityIndicator()
                    : _noMore
                    ? Text('没有更多了', style: TextStyle(color: p.inkTertiary))
                    : TextButton(
                        onPressed: _load,
                        child: Text(_error == null ? '加载更多' : '加载失败，重试'),
                      ),
              ),
            );
          }
          final book = _books[index];
          return Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.hairline, width: 0.5)),
            ),
            child: PlatformBookListRow(
              book: book,
              rank: widget.showRank ? index + 1 : null,
            ),
          );
        },
      ),
    );
  }
}

class PlatformBookListRow extends StatelessWidget {
  const PlatformBookListRow({required this.book, this.rank, super.key});

  final PlatformBook book;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final meta = [
      book.author,
      if (book.category.isNotEmpty) book.category,
      if (book.words >= 10000)
        '${(book.words / 10000).toStringAsFixed(1)}万字'
      else if (book.words > 0)
        '${book.words}字',
    ].where((value) => value.isNotEmpty).join(' · ');
    return Pressable(
      onTap: () => openPlatformBookDetail(context, book.id),
      scale: 0.99,
      haptic: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (rank != null)
              SizedBox(
                width: 24,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: rank! <= 3 ? p.sectionAccent : p.inkTertiary,
                    ),
                  ),
                ),
              ),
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
                  if (book.state.isNotEmpty || book.tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final label in [
                          if (book.state.isNotEmpty) book.state,
                          if (book.tags.isNotEmpty) book.tags.first,
                        ])
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: p.fill,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 10,
                                color: p.inkSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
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
