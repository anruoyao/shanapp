import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:flutter/material.dart';

class DailyReadingStrip extends StatefulWidget {
  const DailyReadingStrip({super.key, required this.shelf, this.api});

  final List<Book> shelf;
  final PlatformApi? api;

  @override
  State<DailyReadingStrip> createState() => _DailyReadingStripState();
}

class _DailyReadingStripState extends State<DailyReadingStrip> {
  static const _limit = 3;
  PlatformApi get _api => widget.api ?? PlatformApi.instance;
  List<Book> _popular = const [];
  bool _loading = false;
  bool _failed = false;
  bool _loaded = false;

  int _platformId(Book book) => book.sourceUrl == PlatformConfig.sourceUrl
      ? PlatformConfig.bookIdOf(book.id) ?? 0
      : 0;

  Iterable<Book> _shelfBooks(List<Book> shelf) =>
      shelf.where((book) => _platformId(book) > 0);

  @override
  void initState() {
    super.initState();
    if (_shelfBooks(widget.shelf).isEmpty) unawaited(_loadPopular());
  }

  @override
  void didUpdateWidget(covariant DailyReadingStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shelfBooks(widget.shelf).isEmpty &&
        _shelfBooks(oldWidget.shelf).isNotEmpty) {
      unawaited(_loadPopular());
    }
  }

  Future<void> _loadPopular() async {
    if (_loading || _loaded) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await _api.books(sort: 'hot');
      if (!mounted) return;
      setState(() {
        _popular = page.list
            .where((book) => book.id > 0)
            .take(_limit)
            .map((book) => book.toBook())
            .toList(growable: false);
        _loading = false;
        _loaded = true;
      });
    } on PlatformApiException {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final collected = _shelfBooks(widget.shelf).take(_limit).toList();
    final books = collected.isEmpty ? _popular : collected;
    if (books.isEmpty && !_loading && !_failed) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = books.length == 1
            ? (constraints.maxWidth - 32).clamp(0.0, 360.0)
            : (constraints.maxWidth * 0.84).clamp(0.0, 360.0);
        final extraTextHeight =
            (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0.0, 40.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Text(
                '每日导读',
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (books.isNotEmpty)
              SizedBox(
                height: 112 + extraTextHeight * 3,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  scrollDirection: Axis.horizontal,
                  itemCount: books.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final book = books[index];
                    return _GuideCard(
                      key: ValueKey('daily-reading-${book.id}'),
                      book: book,
                      width: width,
                      index: index,
                      palette: palette,
                      onTap: () => openPlatformBookDetail(
                        context,
                        _platformId(book),
                        api: _api,
                      ),
                    );
                  },
                ),
              )
            else if (_loading)
              const SizedBox(
                height: 72,
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: '正在加载每日导读',
                    ),
                  ),
                ),
              )
            else
              Center(
                child: TextButton.icon(
                  onPressed: _loadPopular,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('重试加载导读'),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    super.key,
    required this.book,
    required this.width,
    required this.index,
    required this.palette,
    required this.onTap,
  });

  final Book book;
  final double width;
  final int index;
  final AppPalette palette;
  final VoidCallback onTap;

  static const _backgrounds = [
    Color(0xFF506478),
    Color(0xFF665B73),
    Color(0xFF4C6862),
  ];

  @override
  Widget build(BuildContext context) {
    final metadata = [
      book.category.trim(),
      switch (book.status.trim()) {
        '完结' => '已完结',
        '连载' => '连载中',
        final status => status,
      },
    ].where((value) => value.isNotEmpty).join(' · ');
    return SizedBox(
      width: width,
      child: Material(
        color: palette.dark ? palette.fillStrong : _backgrounds[index],
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                PicWidget(book.coverUrl, width: 58, height: 80, radius: 4),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.name.trim().isEmpty ? '未知书名' : book.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        book.author.trim().isEmpty ? '佚名' : book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                      if (metadata.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          metadata,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: Colors.white70,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
