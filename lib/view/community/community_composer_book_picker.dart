part of 'community_composer_page.dart';

const _shelfPreviewCount = 8;
const _shelfBookLimit = 30;
const _bookQueryLimit = 30;
const _searchResultStep = 8;
const _searchResultLimit = 64;
const _bookSearchChannels = ['boy', 'girl'];

class _ComposerBookPicker extends StatefulWidget {
  const _ComposerBookPicker({
    required this.api,
    required this.account,
    required this.selected,
    required this.editable,
    required this.showRequiredError,
    required this.onChanged,
    this.requiredErrorKey,
    super.key,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final List<PlatformBook> selected;
  final bool editable;
  final bool showRequiredError;
  final ValueChanged<List<PlatformBook>> onChanged;
  final GlobalKey? requiredErrorKey;

  @override
  State<_ComposerBookPicker> createState() => _ComposerBookPickerState();
}

class _ComposerBookPickerState extends State<_ComposerBookPicker> {
  final _query = TextEditingController();
  late final PlatformAccount _owner;
  late final int _sessionRevision;

  List<PlatformBook> _shelf = const [];
  bool _shelfLoading = false;
  bool _shelfFailed = false;
  bool _shelfExpanded = false;

  final _results = <int, PlatformBook>{};
  final _nextPages = <String, int>{};
  final _failedChannels = <String>{};
  String? _keyword;
  String? _inputError;
  int _searchRevision = 0;
  int _visibleResults = 0;
  bool _searchLoading = false;
  bool _resultsTruncated = false;

  bool get _ownsSession =>
      mounted &&
      widget.account == _owner &&
      PlatformSession.revision == _sessionRevision &&
      PlatformSession.account == _owner;
  bool get _canEdit => widget.editable && _ownsSession;

  @override
  void initState() {
    super.initState();
    _owner = widget.account;
    _sessionRevision = PlatformSession.revision;
    unawaited(_loadShelf());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _validBookId(int id) => id > 0 && id <= 0xffffffff;

  Future<void> _loadShelf() async {
    if (!_ownsSession || _shelfLoading) return;
    setState(() {
      _shelfLoading = true;
      _shelfFailed = false;
    });
    try {
      final rows = await widget.api.cloudShelf(_owner);
      if (!_ownsSession) return;
      final seen = <int>{};
      final books = <PlatformBook>[];
      // The API already returns the most recently shelved books first.
      for (final row in rows) {
        final id = PlatformConfig.bookIdOf(row.id);
        if (id == null ||
            !_validBookId(id) ||
            PlatformConfig.bookKey(id) != row.id ||
            !seen.add(id)) {
          continue;
        }
        books.add(
          PlatformBook(
            id: id,
            title: row.name,
            author: row.author,
            cover: row.coverUrl,
          ),
        );
        if (books.length == _shelfBookLimit) break;
      }
      setState(() {
        _shelf = books;
        _shelfLoading = false;
      });
    } on Object {
      if (!_ownsSession) return;
      setState(() {
        _shelfFailed = true;
        _shelfLoading = false;
      });
    }
  }

  void _toggleShelf() {
    if (_canEdit) setState(() => _shelfExpanded = !_shelfExpanded);
  }

  void _resetSearch() {
    _searchRevision++;
    _keyword = null;
    _results.clear();
    _nextPages.clear();
    _failedChannels.clear();
    _visibleResults = 0;
    _searchLoading = false;
    _resultsTruncated = false;
  }

  void _onQueryChanged(String query) {
    if (!_canEdit) return;
    final changed = _keyword != null && query.trim() != _keyword;
    if (!changed && _inputError == null) return;
    setState(() {
      _inputError = null;
      if (changed) _resetSearch();
    });
  }

  void _submitSearch() {
    if (!_canEdit) return;
    final keyword = _query.text.trim();
    if (keyword.isEmpty || keyword.runes.length > _bookQueryLimit) {
      setState(() => _inputError = '请输入 1～$_bookQueryLimit 字。');
      return;
    }
    if (_searchLoading && keyword == _keyword) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _resetSearch();
      _keyword = keyword;
      _inputError = null;
      for (final channel in _bookSearchChannels) {
        _nextPages[channel] = 1;
      }
    });
    unawaited(_loadSearchPages());
  }

  Future<PlatformBookPage?> _searchPage(
    String keyword,
    MapEntry<String, int> request,
  ) async {
    try {
      return await widget.api.search(
        keyword,
        page: request.value,
        channel: request.key,
      );
    } on Object {
      return null;
    }
  }

  Future<void> _loadSearchPages() async {
    final keyword = _keyword;
    if (!_canEdit || _searchLoading || keyword == null) return;
    // Retry just the failed channel(s), at the same page. Other channels keep
    // both their successful results and their next page.
    final requests = _nextPages.entries
        .where(
          (entry) =>
              _failedChannels.isEmpty || _failedChannels.contains(entry.key),
        )
        .toList(growable: false);
    if (requests.isEmpty) return;
    final revision = _searchRevision;
    setState(() => _searchLoading = true);
    final pages = await Future.wait([
      for (final request in requests) _searchPage(keyword, request),
    ]);
    if (!_ownsSession || revision != _searchRevision) return;
    setState(() {
      _failedChannels.clear();
      for (final (index, request) in requests.indexed) {
        final page = pages[index];
        if (page == null) {
          _failedChannels.add(request.key);
        } else if (request.value < page.pages) {
          _nextPages[request.key] = request.value + 1;
        } else {
          _nextPages.remove(request.key);
        }
      }
      _mergeSearchPages([
        for (final page in pages)
          if (page != null) page.list,
      ]);
      _showMoreResults();
      _searchLoading = false;
    });
  }

  void _mergeSearchPages(List<List<PlatformBook>> pages) {
    // Interleave channels within a batch so neither is hidden behind the other.
    // Keep previously displayed cards in place, even if a book repeats.
    for (var index = 0; pages.any((page) => index < page.length); index++) {
      for (final page in pages) {
        if (index >= page.length) continue;
        final book = page[index];
        if (!_validBookId(book.id) || _results.containsKey(book.id)) continue;
        if (_results.length == _searchResultLimit) {
          _resultsTruncated = true;
          return;
        }
        _results[book.id] = book;
      }
    }
  }

  void _showMoreResults() {
    _visibleResults = (_visibleResults + _searchResultStep).clamp(
      0,
      _results.length,
    );
  }

  void _loadMoreResults() {
    if (!_canEdit || _searchLoading) return;
    if (_visibleResults < _results.length) {
      setState(_showMoreResults);
    } else if (_failedChannels.isEmpty &&
        _results.length < _searchResultLimit) {
      unawaited(_loadSearchPages());
    }
  }

  void _add(PlatformBook book) {
    if (!_canEdit ||
        !_validBookId(book.id) ||
        widget.selected.length >= _maxBooks ||
        widget.selected.any((item) => item.id == book.id)) {
      return;
    }
    widget.onChanged([...widget.selected, book]);
  }

  void _move(int id, int offset) {
    if (!_canEdit) return;
    final books = [...widget.selected];
    final from = books.indexWhere((book) => book.id == id);
    final to = from + offset;
    if (from < 0 || to < 0 || to >= books.length) return;
    books.insert(to, books.removeAt(from));
    widget.onChanged(books);
  }

  void _remove(int id) {
    if (!_canEdit) return;
    widget.onChanged([
      for (final book in widget.selected)
        if (book.id != id) book,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ownsSession) return const SizedBox.shrink();
    final palette = AppPalette.of(context);
    final accent = palette.dark ? palette.sectionAccent : _composerRed;
    final muted = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: palette.inkSecondary);
    final selectedIds = {for (final book in widget.selected) book.id};
    final canEdit = widget.editable;
    final divider = Divider(height: 27, thickness: 1, color: palette.hairline);
    return _ComposerPanel(
      children: [
        const _SectionLabel('关联作品'),
        const SizedBox(height: 4),
        Text('讨论可选，荐书至少关联 1 部，最多关联 $_maxBooks 部站内作品。', style: muted),
        if (widget.showRequiredError) ...[
          const SizedBox(height: 6),
          KeyedSubtree(
            key: widget.requiredErrorKey,
            child: const _ComposerError('请为荐书关联至少 1 部作品。'),
          ),
        ],
        const SizedBox(height: 16),
        _sectionHeading('我的书架', '优先展示你最近收藏的作品', muted),
        const SizedBox(height: 8),
        if (_shelfLoading)
          _status('正在读取书架…', muted)
        else if (_shelfFailed) ...[
          const _ComposerError('暂时无法读取书架，请重试。'),
          _action('重试', accent, canEdit ? () => unawaited(_loadShelf()) : null),
        ] else if (_shelf.isEmpty)
          _status('书架暂无可关联的站内作品，可在下方搜索。', muted)
        else ...[
          _bookCards(
            _shelf.take(_shelfExpanded ? _shelfBookLimit : _shelfPreviewCount),
            'shelf',
            selectedIds,
            palette,
            accent,
          ),
          if (_shelf.length > _shelfPreviewCount)
            _action(
              _shelfExpanded ? '收起书架' : '查看更多',
              accent,
              canEdit ? _toggleShelf : null,
            ),
        ],
        divider,
        _sectionHeading('站内搜索', '按书名或作者查找站内作品', muted),
        const SizedBox(height: 8),
        _searchField(palette, accent),
        if (_results.isNotEmpty) ...[
          const SizedBox(height: 8),
          _bookCards(
            _results.values.take(_visibleResults),
            'result',
            selectedIds,
            palette,
            accent,
          ),
        ],
        if (_searchLoading)
          _status('正在搜索作品…', muted)
        else if (_failedChannels.isNotEmpty) ...[
          const SizedBox(height: 8),
          _ComposerError(_results.isEmpty ? '搜索作品失败，请重试。' : '部分频道暂时无法搜索，请重试。'),
          _action(
            '重试',
            accent,
            canEdit ? () => unawaited(_loadSearchPages()) : null,
          ),
        ] else if (_keyword != null && _results.isEmpty && _nextPages.isEmpty)
          _status('没有找到匹配的作品。', muted),
        if (!_searchLoading &&
            (_visibleResults < _results.length ||
                (_failedChannels.isEmpty &&
                    _nextPages.isNotEmpty &&
                    _results.length < _searchResultLimit)))
          _action('加载更多', accent, canEdit ? _loadMoreResults : null),
        if (_visibleResults == _results.length &&
            (_resultsTruncated ||
                (_results.length >= _searchResultLimit &&
                    _nextPages.isNotEmpty)))
          _status('仅展示前 $_searchResultLimit 项，可缩小搜索范围。', muted),
        divider,
        _SectionLabel('已选 ${widget.selected.length} / $_maxBooks 本'),
        const SizedBox(height: 2),
        Text('作品按已选顺序展示', style: muted),
        for (final (index, book) in widget.selected.indexed)
          _selectedRow(index, book, palette, muted),
      ],
    );
  }

  Widget _searchField(AppPalette palette, Color accent) => LayoutBuilder(
    builder: (context, constraints) {
      final border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: palette.hairline),
      );
      final field = TextField(
        key: const ValueKey('composer-book-search'),
        controller: _query,
        enabled: widget.editable,
        textInputAction: TextInputAction.search,
        onChanged: _onQueryChanged,
        onSubmitted: (_) => _submitSearch(),
        decoration: InputDecoration(
          hintText: '输入 1～$_bookQueryLimit 字',
          errorText: _inputError,
          errorMaxLines: 2,
          isDense: true,
          constraints: const BoxConstraints(minHeight: 48),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 13,
          ),
          filled: true,
          fillColor: palette.fill,
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(borderSide: BorderSide(color: accent)),
        ),
      );
      final button = _compactOutlinedAction(
        key: const ValueKey('composer-book-search-submit'),
        label: '搜索',
        tooltip: '搜索作品',
        width: 64,
        height: 48,
        visualHeight: 32,
        foreground: palette.ink,
        background: palette.fill,
        border: palette.cardBorder,
        onPressed: widget.editable && !_searchLoading ? _submitSearch : null,
      );
      if (_stackControls(context, constraints)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [field, const SizedBox(height: 6), button],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: field),
          const SizedBox(width: 8),
          button,
        ],
      );
    },
  );

  Widget _bookCards(
    Iterable<PlatformBook> books,
    String source,
    Set<int> selectedIds,
    AppPalette palette,
    Color accent,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 8.0;
      final twoColumns =
          constraints.maxWidth >= 304 &&
          MediaQuery.textScalerOf(context).scale(14) <= 17.5;
      final width = twoColumns
          ? (constraints.maxWidth - spacing) / 2
          : constraints.maxWidth;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final book in books)
            SizedBox(
              width: width,
              child: _bookCard(
                book,
                source,
                selectedIds.contains(book.id),
                palette,
                accent,
              ),
            ),
        ],
      );
    },
  );

  Widget _bookCard(
    PlatformBook book,
    String source,
    bool selected,
    AppPalette palette,
    Color accent,
  ) {
    final title = _bookTitle(book);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.dark ? palette.fill : const Color(0xFFFAF8F5),
        border: Border.all(color: palette.hairline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          children: [
            ExcludeSemantics(
              child: PicWidget(
                book.cover,
                baseUrl: PlatformConfig.webBase,
                width: 30,
                height: 42,
                radius: 3,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (book.author.trim().isNotEmpty)
                    Text(
                      book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            _compactOutlinedAction(
              key: ValueKey('composer-$source-add-${book.id}'),
              label: selected ? '已选' : '添加',
              tooltip: selected ? '已选《$title》' : '添加《$title》',
              width: 48,
              height: 44,
              visualHeight: 30,
              foreground: selected ? palette.inkTertiary : palette.inkSecondary,
              background: palette.sheet,
              border: palette.cardBorder,
              onPressed:
                  widget.editable &&
                      !selected &&
                      widget.selected.length < _maxBooks
                  ? () => _add(book)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _selectedRow(
    int index,
    PlatformBook book,
    AppPalette palette,
    TextStyle? muted,
  ) {
    final title = _bookTitle(book);
    final byline = [
      '第 ${index + 1} 部',
      if (book.author.trim().isNotEmpty) book.author,
    ].join(' · ');
    final identity = Row(
      children: [
        ExcludeSemantics(
          child: PicWidget(
            book.cover,
            key: ValueKey('composer-selected-cover-${book.id}'),
            baseUrl: PlatformConfig.webBase,
            width: 44,
            height: 60,
            radius: 5,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                byline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ],
          ),
        ),
      ],
    );
    final actionStyle = TextButton.styleFrom(
      foregroundColor: palette.inkSecondary,
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 7),
    );
    Widget action(String label, VoidCallback? callback) => Tooltip(
      message: '$label《$title》',
      child: TextButton(
        onPressed: widget.editable ? callback : null,
        style: actionStyle,
        child: Text(label),
      ),
    );
    final actions = Wrap(
      alignment: WrapAlignment.end,
      children: [
        action('上移', index > 0 ? () => _move(book.id, -1) : null),
        action(
          '下移',
          index + 1 < widget.selected.length ? () => _move(book.id, 1) : null,
        ),
        action('移除', () => _remove(book.id)),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
      decoration: BoxDecoration(
        color: palette.dark ? palette.fill : const Color(0xFFFAF8F5),
        border: Border.all(color: palette.hairline),
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < 350 ||
                MediaQuery.textScalerOf(context).scale(14) > 17.5
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [identity, actions],
              )
            : Row(
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 6),
                  actions,
                ],
              ),
      ),
    );
  }

  bool _stackControls(BuildContext context, BoxConstraints constraints) =>
      constraints.maxWidth < 240 ||
      MediaQuery.textScalerOf(context).scale(14) > 21;

  Widget _compactOutlinedAction({
    required Key key,
    required String label,
    required String tooltip,
    required double width,
    required double height,
    required double visualHeight,
    required Color foreground,
    required Color background,
    required Color border,
    required VoidCallback? onPressed,
  }) {
    final enabled = onPressed != null;
    final action = SizedBox(
      width: width,
      height: height,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: key,
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Container(
              height: visualHeight,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              decoration: BoxDecoration(
                color: background,
                border: Border.all(color: border),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: foreground),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Tooltip(message: tooltip, child: action),
    );
  }

  Widget _sectionHeading(String title, String detail, TextStyle? muted) =>
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 270 ||
              MediaQuery.textScalerOf(context).scale(14) > 18) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionLabel(title),
                const SizedBox(height: 3),
                Text(detail, style: muted),
              ],
            );
          }
          return Row(
            children: [
              _SectionLabel(title),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  detail,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted,
                ),
              ),
            ],
          );
        },
      );

  String _bookTitle(PlatformBook book) =>
      book.title.trim().isEmpty ? '未命名作品' : book.title;

  Widget _status(String message, TextStyle? style) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Semantics(liveRegion: true, child: Text(message, style: style)),
  );

  Widget _action(String label, Color accent, VoidCallback? onPressed) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: accent,
        minimumSize: const Size(48, 44),
      ),
      child: Text(label),
    ),
  );
}
