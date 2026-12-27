import 'dart:async';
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
import 'package:book/reader/reader_preferences.dart';
import 'package:book/route/routes.dart';
import 'package:book/view/book/subscription_flow.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:book/widgets/pressable.dart';
import 'package:book/widgets/skeleton.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart' show Bookmark;
import 'package:remixicon/remixicon.dart';

typedef _ChapterItem = ({int index, PlatformChapter chapter});

enum _CatalogTab { catalog, latest, history, bookmarks }

/// 章节目录、最近更新、阅读位置与本机书签。
class ChapterListPage extends StatefulWidget {
  const ChapterListPage(this.info, {super.key, this.api});

  final BookInfo info;
  final PlatformApi? api;

  @override
  State<ChapterListPage> createState() => _ChapterListPageState();
}

class _ChapterListPageState extends State<ChapterListPage> {
  static const int _columns = 3;
  static const _bookmarkStore = LocalReaderBookmarkStore();

  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _subscription = SubscriptionFlow();

  late final Book _book = widget.info.toBook();

  List<PlatformChapter> _chapters = const [];
  List<_ChapterItem> _latest = const [];
  List<Bookmark> _bookmarks = const [];
  _CatalogTab _tab = _CatalogTab.catalog;
  bool _loading = true;
  bool _progressLoading = true;
  bool _openingReader = false;
  String? _error;
  bool _descending = false;
  bool _grid = false;
  String _query = '';
  int _currentIndex = -1;
  int _catalogGeneration = 0;
  int _bookmarksGeneration = 0;

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      final value = _search.text.trim();
      if (value == _query) return;
      setState(() => _query = value);
    });
    PlatformSession.changes.addListener(_onAccountChanged);
    unawaited(_load());
    unawaited(_loadBookmarks());
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_onAccountChanged);
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onAccountChanged() {
    setState(() {
      _currentIndex = -1;
      _progressLoading = true;
    });
    unawaited(_load());
  }

  Future<void> _load({bool showLoading = true}) async {
    final generation = ++_catalogGeneration;
    final account = PlatformSession.account;
    final revision = PlatformSession.revision;
    bool isCurrent() =>
        mounted &&
        generation == _catalogGeneration &&
        revision == PlatformSession.revision &&
        account == PlatformSession.account;

    // A background refresh can supersede an in-flight foreground load.
    final canKeepCatalog = !showLoading && !_loading && _error == null;
    if (showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final bookId = PlatformConfig.bookIdOf(
      _book.bookUrl.trim().isNotEmpty ? _book.bookUrl : _book.id,
    );
    if (bookId == null || bookId <= 0) {
      setState(() {
        _error = '平台书籍缺少有效 ID';
        _loading = false;
        _progressLoading = false;
      });
      return;
    }
    try {
      final chapters = await (widget.api ?? PlatformApi.instance).allChapters(
        bookId,
      );
      if (!isCurrent()) return;
      final latest =
          <({DateTime? date, _ChapterItem item})>[
            for (final (index, chapter) in chapters.indexed)
              (
                date: DateTime.tryParse(chapter.updateTime.trim()),
                item: (index: index, chapter: chapter),
              ),
          ]..sort((a, b) {
            final aDate = a.date;
            final bDate = b.date;
            if (aDate != null && bDate != null) {
              final dateOrder = bDate.compareTo(aDate);
              if (dateOrder != 0) return dateOrder;
            } else if (aDate != null || bDate != null) {
              return aDate != null ? -1 : 1;
            }
            return b.item.index.compareTo(a.item.index);
          });
      setState(() {
        final readingId = _currentIndex >= 0 && _currentIndex < _chapters.length
            ? _chapters[_currentIndex].id
            : null;
        _chapters = chapters;
        _latest = latest.take(12).map((entry) => entry.item).toList();
        _currentIndex = readingId == null
            ? -1
            : chapters.indexWhere((chapter) => chapter.id == readingId);
        _error = null;
        _loading = false;
      });
    } on Object catch (e) {
      if (!isCurrent()) return;
      if (!canKeepCatalog) {
        setState(() {
          _error = e is PlatformApiException ? e.message : '获取目录失败：$e';
          _loading = false;
          _progressLoading = false;
        });
        return;
      }
    }
    if (isCurrent()) {
      await _refreshCurrentIndex(account, isCurrent);
    }
  }

  Future<void> _refreshCurrentIndex(
    PlatformAccount? account,
    bool Function() isCurrent,
  ) async {
    final chapters = _chapters;
    var current = -1;
    try {
      current = await _resolveCurrentIndex(chapters, account);
    } on Object {
      // A progress lookup must not prevent opening the catalog.
    }
    if (isCurrent()) {
      setState(() {
        _currentIndex = current;
        _progressLoading = false;
      });
    }
  }

  Future<void> _loadBookmarks() async {
    final generation = ++_bookmarksGeneration;
    final bookmarks = await _bookmarkStore.load(_book.id);
    if (!mounted || generation != _bookmarksGeneration) return;
    bookmarks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    setState(() => _bookmarks = bookmarks);
  }

  /// 当前阅读位置对应的章节序号；目录为空或进度失效时返回 -1。
  Future<int> _resolveCurrentIndex(
    List<PlatformChapter> chapters,
    PlatformAccount? account,
  ) async {
    if (chapters.isEmpty) return -1;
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
      if (savedId is String && savedId.isNotEmpty) {
        return chapters.indexWhere(
          (c) => PlatformConfig.chapterKey(_book.id, c.id) == savedId,
        );
      }
      index = (data?['chapterIndex'] as num?)?.toInt() ?? index;
    } on Object {
      // 进度锚点不可用时退回书架记录的章节序号。
    }
    return index >= 0 && index < chapters.length ? index : -1;
  }

  /// 过滤 + 排序后的可见章节，保留其在完整目录中的序号（阅读页章节索引）。
  List<_ChapterItem> get _visible {
    final query = _query.toLowerCase();
    final items = <_ChapterItem>[
      for (var i = 0; i < _chapters.length; i++)
        if (query.isEmpty || _chapters[i].title.toLowerCase().contains(query))
          (index: i, chapter: _chapters[i]),
    ];
    return _descending ? items.reversed.toList() : items;
  }

  Future<void> _openChapter([_ChapterItem? item, int? offset]) async {
    if (_openingReader) return;
    _openingReader = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Routes.navigateTo(
        context,
        Routes.read,
        params: {
          'read': jsonEncode(_book),
          if (item != null) 'index': '${item.index}',
          if (item != null) 'chapterId': '${item.chapter.id}',
          if (offset != null) 'offset': '$offset',
        },
      );
    } finally {
      _openingReader = false;
    }
    if (!mounted) return;
    unawaited(_load(showLoading: false));
    unawaited(_loadBookmarks());
  }

  double _rowExtent() {
    final scaler = MediaQuery.textScalerOf(context);
    final title = scaler.scale(15) * 1.2;
    return _grid
        ? (title + 22).clamp(48.0, double.infinity)
        : title + scaler.scale(12) * 1.2 + 29;
  }

  void _locateCurrent() {
    if (_currentIndex < 0 || !_scroll.hasClients) return;
    final position = _visible.indexWhere((e) => e.index == _currentIndex);
    if (position < 0) return;
    final perRow = _grid ? _columns : 1;
    final offset = (position ~/ perRow) * _rowExtent() - 16;
    _scroll.animateTo(
      offset.clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('catalog', _catalogScreen(context));

  Widget _catalogScreen(BuildContext context) {
    final p = AppPalette.of(context);
    final name = _book.name.trim();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: DefaultTabController(
        length: _CatalogTab.values.length,
        child: Scaffold(
          backgroundColor: p.sheet,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _TopBar(
                  palette: p,
                  title: name.isEmpty ? '章节列表' : name,
                  grid: _grid,
                  onToggleView: _tab == _CatalogTab.catalog
                      ? () => setState(() => _grid = !_grid)
                      : null,
                ),
                TabBar(
                  labelColor: p.sectionAccent,
                  unselectedLabelColor: p.inkSecondary,
                  indicatorColor: p.sectionAccent,
                  dividerColor: p.hairline,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  onTap: (index) {
                    FocusScope.of(context).unfocus();
                    setState(() => _tab = _CatalogTab.values[index]);
                  },
                  tabs: const [
                    Tab(text: '目录'),
                    Tab(text: '最新'),
                    Tab(text: '足迹'),
                    Tab(text: '书签'),
                  ],
                ),
                Expanded(child: _body(p)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppPalette p) {
    if (_tab == _CatalogTab.bookmarks) return _bookmarkList(p);
    if (_loading) return _Skeleton(palette: p);
    final error = _error;
    if (error != null) {
      return _ErrorView(message: error, onRetry: _load);
    }
    return switch (_tab) {
      _CatalogTab.catalog => _catalog(p),
      _CatalogTab.latest => _latestList(p),
      _CatalogTab.history => _history(p),
      _CatalogTab.bookmarks => _bookmarkList(p),
    };
  }

  Widget _catalog(AppPalette p) {
    final items = _visible;
    final perRow = _grid ? _columns : 1;
    final rows = (items.length / perRow).ceil();
    final showLocate = items.any((item) => item.index == _currentIndex);
    final showSubscription = widget.info.paidBook && _chapters.isNotEmpty;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Column(
      children: [
        _header(p, items.length),
        Expanded(
          child: Stack(
            children: [
              ListView.builder(
                key: const PageStorageKey('chapter-catalog'),
                controller: _scroll,
                padding: EdgeInsets.only(
                  bottom:
                      bottomInset +
                      (showLocate ? 64 : 16) +
                      (showSubscription ? 68 : 0),
                ),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemExtent: _rowExtent(),
                itemCount: items.isEmpty ? 1 : rows,
                itemBuilder: (context, row) => items.isEmpty
                    ? Center(
                        child: Text(
                          _query.isEmpty ? '暂无章节' : '没有找到相关章节',
                          style: TextStyle(fontSize: 13, color: p.inkSecondary),
                        ),
                      )
                    : _row(p, items, row, perRow),
              ),
              if (showLocate)
                Positioned(
                  right: 16,
                  bottom: 12 + bottomInset,
                  child: _LocateButton(palette: p, onTap: _locateCurrent),
                ),
            ],
          ),
        ),
        if (showSubscription)
          Container(
            decoration: BoxDecoration(
              color: p.sheet,
              border: Border(top: BorderSide(color: p.hairline)),
            ),
            padding: EdgeInsets.fromLTRB(16, 8, 16, bottomInset + 8),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _subscribeBook,
                    icon: const Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 17,
                    ),
                    label: const Text('全书订阅 / 补订新增章节'),
                  ),
                ),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _subscribeRange,
                    icon: const Icon(Icons.format_list_numbered, size: 17),
                    label: const Text('选择章节范围'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  int? get _platformBookId => PlatformConfig.bookIdOf(
    _book.bookUrl.trim().isNotEmpty ? _book.bookUrl : _book.id,
  );

  Future<void> _subscribeBook() async {
    final bookId = _platformBookId;
    if (bookId == null || bookId <= 0) return;
    await _subscription.subscribeBook(
      context,
      widget.api ?? PlatformApi.instance,
      bookId,
      retry: () => _load(showLoading: false),
    );
  }

  Future<void> _subscribeRange() async {
    final bookId = _platformBookId;
    if (bookId == null || bookId <= 0) return;
    await _subscription.subscribeChapterRange(
      context,
      widget.api ?? PlatformApi.instance,
      bookId,
      catalog: _chapters,
      retry: () => _load(showLoading: false),
    );
  }

  Widget _latestList(AppPalette p) {
    if (_latest.isEmpty) {
      return _emptyTab(p, RemixIcons.time_line, '暂无更新章节');
    }
    return ListView(
      key: const PageStorageKey('chapter-latest'),
      padding: EdgeInsets.only(
        bottom: 16 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _sectionLabel(p, '最近更新 · ${_latest.length}章'),
        for (final item in _latest) _chapterTile(p, item),
      ],
    );
  }

  Widget _history(AppPalette p) {
    if (_progressLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final index = _currentIndex;
    if (index < 0 || index >= _chapters.length) {
      return _emptyTab(
        p,
        RemixIcons.history_line,
        '还没有阅读记录',
        detail: '开始阅读后，可在这里继续上次的位置。',
      );
    }
    return ListView(
      padding: EdgeInsets.only(
        bottom: 16 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _sectionLabel(p, '上次阅读'),
        _chapterTile(p, (
          index: index,
          chapter: _chapters[index],
        ), resume: true),
      ],
    );
  }

  Widget _bookmarkList(AppPalette p) {
    if (_bookmarks.isEmpty) {
      return _emptyTab(
        p,
        RemixIcons.bookmark_line,
        '还没有书签',
        detail: '在阅读器中添加书签，即可从这里回到原页。',
      );
    }
    return ListView.builder(
      key: const PageStorageKey('chapter-bookmarks'),
      padding: EdgeInsets.only(
        bottom: 16 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: _bookmarks.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return _sectionLabel(p, '本机书签 · ${_bookmarks.length}条');
        final mark = _bookmarks[i - 1];
        final title = mark.chapterTitle.trim();
        final date = mark.createdAt > 0
            ? DateTime.fromMillisecondsSinceEpoch(mark.createdAt).toString()
            : '';
        final item = _loading || _error != null ? null : _bookmarkItem(mark);
        return _CatalogTile(
          palette: p,
          leading: Icon(
            RemixIcons.bookmark_line,
            size: 18,
            color: p.sectionAccent,
          ),
          title: title.isEmpty ? '第${mark.chapterIndex + 1}章' : title,
          subtitle: _shortDate(date),
          trailing: Icon(
            CupertinoIcons.chevron_right,
            size: 14,
            color: p.inkSecondary,
          ),
          onTap: item != null
              ? () => _openChapter(item, mark.charOffset)
              : null,
        );
      },
    );
  }

  _ChapterItem? _bookmarkItem(Bookmark bookmark) {
    final index = bookmark.chapterIndex;
    final title = bookmark.chapterTitle.trim();
    final indexed = index >= 0 && index < _chapters.length
        ? (index: index, chapter: _chapters[index])
        : null;
    if (title.isEmpty || indexed?.chapter.title.trim() == title) return indexed;

    _ChapterItem? match;
    for (final (i, chapter) in _chapters.indexed) {
      if (chapter.title.trim() != title) continue;
      if (match != null) return null;
      match = (index: i, chapter: chapter);
    }
    // Older bookmarks have no stable ID; titles may have since been edited.
    return match ?? indexed;
  }

  Widget _sectionLabel(AppPalette p, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: p.inkSecondary,
      ),
    ),
  );

  Widget _emptyTab(
    AppPalette p,
    IconData icon,
    String title, {
    String? detail,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(icon, size: 30, color: p.inkTertiary),
            Text(
              title,
              style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
            ),
            if (detail != null)
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.inkSecondary),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(AppPalette p, int visibleCount) {
    final count = _query.isEmpty ? '共${_chapters.length}章' : '匹配$visibleCount章';
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _searchField(p),
          Row(
            children: [
              Expanded(
                child: Text(
                  count,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: p.inkSecondary),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _descending = !_descending),
                icon: const Icon(RemixIcons.arrow_up_down_line, size: 15),
                label: Text(_descending ? '正序' : '倒序'),
                style: TextButton.styleFrom(
                  foregroundColor: p.inkSecondary,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
            ],
          ),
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

  Widget _row(AppPalette p, List<_ChapterItem> items, int row, int perRow) {
    if (!_grid) return _chapterTile(p, items[row]);
    final start = row * perRow;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var col = 0; col < perRow; col++)
            Expanded(
              child: start + col < items.length
                  ? _gridCell(p, items[start + col], col == perRow - 1)
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }

  String _chapterTitle(_ChapterItem item) {
    final title = item.chapter.title.trim();
    return title.isEmpty ? '第${item.index + 1}章' : title;
  }

  bool _locked(PlatformChapter chapter) => !chapter.isFree && !chapter.bought;

  Widget _lockIcon(AppPalette p) => Tooltip(
    message: '未订阅',
    child: Icon(RemixIcons.lock_line, size: 15, color: p.inkSecondary),
  );

  Widget _chapterTile(AppPalette p, _ChapterItem item, {bool resume = false}) {
    final isCurrent = item.index == _currentIndex;
    final chapter = item.chapter;
    final date = _shortDate(chapter.updateTime);
    return _CatalogTile(
      palette: p,
      active: isCurrent,
      leading: isCurrent
          ? Icon(RemixIcons.book_open_line, size: 17, color: p.sectionAccent)
          : Text(
              '${item.index + 1}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: p.inkSecondary),
            ),
      title: _chapterTitle(item),
      subtitle: [
        if (chapter.words > 0) '${chapter.words}字',
        if (date.isNotEmpty) date,
      ].join(' · '),
      trailing: _locked(chapter)
          ? _lockIcon(p)
          : resume
          ? Icon(CupertinoIcons.chevron_right, size: 14, color: p.inkSecondary)
          : null,
      onTap: resume ? () => _openChapter() : () => _openChapter(item),
    );
  }

  Widget _gridCell(AppPalette p, _ChapterItem item, bool lastColumn) {
    final isCurrent = item.index == _currentIndex;
    return InkWell(
      onTap: () => _openChapter(item),
      child: Container(
        decoration: BoxDecoration(
          color: isCurrent ? p.sectionAccent.withValues(alpha: 0.08) : null,
          border: lastColumn
              ? null
              : Border(right: BorderSide(color: p.hairline)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Flexible(
              child: Text(
                _chapterTitle(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  color: isCurrent ? p.sectionAccent : p.ink,
                ),
              ),
            ),
            if (_locked(item.chapter)) _lockIcon(p),
          ],
        ),
      ),
    );
  }
}

class _CatalogTile extends StatelessWidget {
  const _CatalogTile({
    required this.palette,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.active = false,
    this.trailing,
  });

  final AppPalette palette;
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool active;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Material(
      color: active
          ? Color.alphaBlend(p.sectionAccent.withValues(alpha: 0.08), p.sheet)
          : p.sheet,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.hairline)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          child: Row(
            spacing: 10,
            children: [
              SizedBox(width: 24, child: Center(child: leading)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.2,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active ? p.sectionAccent : p.ink,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          color: p.inkSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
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
  final VoidCallback? onToggleView;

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
          if (onToggleView == null)
            const SizedBox(width: 40)
          else
            IconButton(
              onPressed: onToggleView,
              tooltip: grid ? '切换列表视图' : '切换网格视图',
              icon: Icon(
                grid ? RemixIcons.list_view : RemixIcons.grid_line,
                size: 19,
                color: p.inkSecondary,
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
  return '${parsed.year}-${two(parsed.month)}-${two(parsed.day)}';
}
