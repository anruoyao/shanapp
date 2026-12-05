import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/widgets/pressable.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// 通用平台书单页：榜单、分类、最近更新等共用一个分页列表。
class PlatformBookListPage extends StatefulWidget {
  const PlatformBookListPage({
    required this.title,
    required this.loadPage,
    this.showRank = false,
    super.key,
  });

  final String title;
  final Future<PlatformBookPage> Function(int page) loadPage;

  /// 显示 1/2/3 名次序号（榜单场景）。
  final bool showRank;

  @override
  State<PlatformBookListPage> createState() => _PlatformBookListPageState();
}

class _PlatformBookListPageState extends State<PlatformBookListPage> {
  final _scroll = ScrollController();
  final List<PlatformBook> _books = [];
  int _page = 1;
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
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 240) {
      _load();
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    if (!refresh && _noMore) return;
    if (refresh) {
      _page = 1;
      _books.clear();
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
        _books.addAll(result.list);
        _noMore = result.list.isEmpty || result.page >= result.pages;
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
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: Text(widget.title),
      ),
      body: p.dark
          ? _listView(p)
          : RefreshIndicator(
              onRefresh: () => _load(refresh: true),
              color: p.accent,
              backgroundColor: p.sheet,
              child: _books.isEmpty ? _emptyView(p) : _listView(p),
            ),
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
        itemCount: _books.length + (_loading || _noMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _books.length) {
            return SizedBox(
              height: 56,
              child: Center(
                child: _loading
                    ? const CupertinoActivityIndicator()
                    : Text(
                        '没有更多了',
                        style: TextStyle(
                          fontSize: 11,
                          color: p.inkTertiary,
                        ),
                      ),
              ),
            );
          }
          final book = _books[index];
          return Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: p.hairline, width: 0.5),
              ),
            ),
            child: _BookRow(
              book: book,
              rank: widget.showRank ? index + 1 : null,
              palette: p,
              onTap: () => openPlatformBookDetail(context, book.id),
            ),
          );
        },
      ),
    );
  }
}

class _BookRow extends StatelessWidget {
  const _BookRow({
    required this.book,
    required this.palette,
    required this.onTap,
    this.rank,
  });

  final PlatformBook book;
  final int? rank;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final meta = [
      book.author,
      if (book.category.isNotEmpty) book.category,
      if (book.words > 0) '${(book.words / 10000).toStringAsFixed(1)}万字',
    ].where((value) => value.isNotEmpty).join(' · ');
    return Pressable(
      onTap: onTap,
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
                      color: rank! <= 3
                          ? p.sectionAccent
                          : p.inkTertiary,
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
                  if (book.state.isNotEmpty) ...[
                    const SizedBox(height: 4),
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
                        book.state,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: p.inkSecondary,
                        ),
                      ),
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
