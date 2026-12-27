import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/common/app_log.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_activity.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_content_repository.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_paragraph_comments.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/reader/reader_preferences.dart';
import 'package:book/reader/sample_reader_content.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/paragraph_comment_sheet.dart';
import 'package:book/view/book/reader_title_page.dart';
import 'package:book/view/book/subscription_flow.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart' as reader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Existing shelf/detail routes enter the new reader through this single host.
class ReadBook extends ConsumerStatefulWidget {
  const ReadBook(
    this.book, {
    super.key,
    this.reading = false,
    this.chapterIndex,
    this.chapterId,
    this.startCharOffset,
    this.api,
  });

  final Book book;
  final bool reading;
  final PlatformApi? api;

  /// 起始章节索引；为空时按已保存的阅读进度打开。
  final int? chapterIndex;

  /// 从平台目录进入时，优先用稳定 ID 而不是可能已改变的章节序号。
  final int? chapterId;
  final int? startCharOffset;

  @override
  ConsumerState<ReadBook> createState() => _ReadBookState();
}

class _ReadBookState extends ConsumerState<ReadBook> {
  final _controller = reader.BookReaderController();
  final _commentsRefresh = ValueNotifier<int>(0);
  final _comments = LocalReaderCommentStore();
  final _subscription = SubscriptionFlow();
  late final _api = widget.api ?? PlatformApi.instance;
  final _paragraphs = <int, List<PlatformParagraph>>{};
  final _paragraphRequests = <int, Future<List<PlatformParagraph>>>{};
  Map<int, Map<int, int>> _paragraphCounts = const {};
  int? _lastParagraphChapter;
  bool _commentSheetOpen = false;

  bool get _supportsParagraphComments =>
      widget.book.sourceUrl != SampleReaderContent.sourceUrl;
  late final reader.ReaderConfig _config;
  late final PlatformBookSource _source;
  late final PlatformReaderProgressStore _progress;
  Timer? _settingsTimer;
  bool _closing = false;
  bool _canPop = false;
  Future<PlatformBookDetail?>? _titleDetails;

  bool _canSavePosition() {
    final position = _controller.position;
    if (position == null) return false;
    if (position.isTitlePage) return true;
    if (_config.flipType == reader.FlipType.scrollVertical) {
      return _controller.chapterBody(position.chapterIndex) != null;
    }
    return _controller.isReady;
  }

  @override
  void initState() {
    super.initState();
    final shelf = ref.read(shelfModelProvider);
    _config = ReaderPreferences.loadConfig()..addListener(_saveSettingsLater);
    _source = PlatformBookSource(
      book: widget.book,
      repository: widget.book.sourceUrl == SampleReaderContent.sourceUrl
          ? const SampleReaderContent()
          : ref.read(novelContentRepositoryProvider),
    );
    _progress = PlatformReaderProgressStore(
      source: _source,
      books: ref.read(readerBookRepositoryProvider),
      api: _api,
      canSave: _canSavePosition,
      onSaved: (progress) {
        if (mounted) shelf.updReadBookProcess(progress);
      },
    );
    if (widget.book.sourceUrl == PlatformConfig.sourceUrl) {
      PlatformSession.changes.addListener(_onSessionChanged);
    }
  }

  void _onSessionChanged() {
    _paragraphs.clear();
    _paragraphRequests.clear();
    _lastParagraphChapter = null;
    _controller.invalidateChapterContent();
    if (mounted) setState(() => _paragraphCounts = const {});
  }

  Future<PlatformBookDetail?> _loadTitleDetails() async {
    final book = widget.book;
    if (book.sourceUrl != PlatformConfig.sourceUrl) return null;
    final id = PlatformConfig.bookIdOf(
      book.bookUrl.trim().isEmpty ? book.id : book.bookUrl,
    );
    if (id == null || id <= 0) return null;
    try {
      return await _api.book(id);
    } on PlatformApiException catch (error) {
      AppLog.w('Reader', 'book details unavailable', error: error);
      return null;
    }
  }

  Widget _buildTitlePage(BuildContext context, reader.ReaderTheme theme) {
    return FutureBuilder<PlatformBookDetail?>(
      future: _titleDetails ??= _loadTitleDetails(),
      builder: (context, snapshot) => ReaderTitlePage(
        book: widget.book,
        theme: theme,
        chapterCount: _controller.chapterCount,
        detail: snapshot.data,
        onCatalog: () => unawaited(_controller.openCatalog()),
      ),
    );
  }

  void _saveSettingsLater() {
    _settingsTimer?.cancel();
    _settingsTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_saveSettings());
    });
  }

  Future<void> _saveSettings() async {
    try {
      await ReaderPreferences.saveConfig(_config);
    } on Object catch (error) {
      AppLog.w('Reader', 'settings save failed', error: error);
    }
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_onSessionChanged);
    final position = _controller.position;
    if (position != null) {
      unawaited(_progress.save(widget.book.id, position));
    }
    _settingsTimer?.cancel();
    _config.removeListener(_saveSettingsLater);
    unawaited(_saveSettings());
    _controller.dispose();
    _commentsRefresh.dispose();
    _config.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    try {
      final position = _controller.position;
      if (position != null) {
        await _progress.save(widget.book.id, position);
      }
      await _progress.flush();
      await _saveSettings();
      if (!mounted) return;
      final shelf = ref.read(shelfModelProvider);
      if (!shelf.isOnShelf(widget.book.id)) {
        final add = await showDialog<bool>(
          context: context,
          builder: (context) =>
              _AddToShelfDialog(book: _source.book, readerTheme: _config.theme),
        );
        if (add == null || !mounted) return;
        if (add) {
          await shelf.addBook(_source.book);
        }
      }
      await _progress.syncBeforeClosing();
      if (!mounted) return;
      setState(() => _canPop = true);
      Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('退出前保存失败，请重试：$error')));
      }
    } finally {
      _closing = false;
    }
  }

  int? _platformChapterId(int chapter) {
    final catalog = _source.chapters;
    if (chapter < 0 || chapter >= catalog.length) return null;
    return int.tryParse(catalog[chapter].url.trim());
  }

  void _onPositionChanged(reader.ReadingPosition position) {
    if (position.isTitlePage) return;
    final chapter = position.chapterIndex;
    if (_lastParagraphChapter == chapter ||
        _controller.chapterBody(chapter) == null) {
      return;
    }
    final id = _platformChapterId(chapter);
    if (id == null) return;
    _lastParagraphChapter = chapter;
    if (_paragraphs.containsKey(chapter)) return;
    unawaited(
      _loadParagraphs(chapter, id).then<void>(
        (_) {},
        onError: (Object error) {
          AppLog.w('Reader', 'paragraph comments unavailable', error: error);
        },
      ),
    );
  }

  Future<List<PlatformParagraph>> _loadParagraphs(int chapter, int chapterId) {
    return _paragraphRequests.putIfAbsent(chapter, () async {
      final revision = PlatformSession.revision;
      try {
        final published = await _api.paragraphCommentSummary(chapterId);
        if (!mounted || PlatformSession.revision != revision) return const [];
        final body = _controller.chapterBody(chapter);
        final matches = body == null
            ? const <PlatformParagraph>[]
            : PlatformParagraph.match(body, published);
        if (mounted && matches.isNotEmpty) {
          _paragraphs[chapter] = matches;
          _updateCounts(chapter, matches);
        }
        return matches;
      } finally {
        if (PlatformSession.revision == revision) {
          _paragraphRequests.remove(chapter);
        }
      }
    });
  }

  void _updateCounts(int chapter, List<PlatformParagraph> paragraphs) {
    final expired = _paragraphs.length > 12 ? _paragraphs.keys.first : null;
    if (expired != null) _paragraphs.remove(expired);
    setState(() {
      _paragraphCounts = {
        for (final entry in _paragraphCounts.entries)
          if (entry.key != expired && entry.key != chapter)
            entry.key: entry.value,
        if (paragraphs.isNotEmpty)
          chapter: {
            for (var i = 0; i < paragraphs.length; i++)
              if (paragraphs[i].count > 0) i: paragraphs[i].count,
          },
      };
    });
  }

  Future<void> _openParagraphComments(int chapter, int index) async {
    final id = _platformChapterId(chapter);
    final body = _controller.chapterBody(chapter);
    if (_commentSheetOpen || id == null || body == null) return;
    final paragraphs = reader.readerParagraphsOf(body);
    if (index < 0 || index >= paragraphs.length) return;

    _commentSheetOpen = true;
    _controller.stopAutoTurn();
    try {
      final readerTheme = _config.theme;
      final colors =
          ColorScheme.fromSeed(
            seedColor: const Color(0xFFB34E32),
            brightness: readerTheme.isDark ? Brightness.dark : Brightness.light,
          ).copyWith(
            surface: readerTheme.panelColor,
            onSurface: readerTheme.textColor,
          );
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: readerTheme.panelColor,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        enableDrag: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (context) => FractionallySizedBox(
          heightFactor: 0.82,
          child: Theme(
            data: ThemeData(
              fontFamily: _config.fontFamily,
              colorScheme: colors,
            ),
            child: ParagraphCommentSheet(
              api: _api,
              chapterId: id,
              quote: paragraphs[index],
              resolveParagraph: () async {
                final matches =
                    _paragraphs[chapter] ?? await _loadParagraphs(chapter, id);
                if (index >= matches.length) {
                  throw PlatformApiException(409, publishedParagraphMismatch);
                }
                return matches[index];
              },
              onStale: () {
                if (!mounted) return;
                _paragraphs.remove(chapter);
                _updateCounts(chapter, const []);
              },
              onRefreshChapter: _source.repository is PlatformContentRepository
                  ? () async {
                      final repo =
                          _source.repository as PlatformContentRepository;
                      final sessionRevision = PlatformSession.revision;
                      final refreshed = await repo.refreshChapter(
                        widget.book,
                        _source.chapters[chapter],
                      );
                      if (!mounted ||
                          PlatformSession.revision != sessionRevision) {
                        return;
                      }
                      _controller.replaceChapterBody(chapter, refreshed);
                      _lastParagraphChapter = null;
                      _onPositionChanged(
                        reader.ReadingPosition(
                          chapterIndex: chapter,
                          charOffset: 0,
                        ),
                      );
                    }
                  : null,
              onCountChanged: (count) {
                if (!mounted) return;
                final matches = _paragraphs[chapter];
                if (matches == null || index >= matches.length) return;
                final paragraph = matches[index];
                if (paragraph.count == count) return;
                matches[index] = PlatformParagraph(
                  paragraph.number,
                  paragraph.hash,
                  count,
                );
                _updateCounts(chapter, matches);
              },
            ),
          ),
        ),
      );
    } finally {
      _commentSheetOpen = false;
    }
  }

  Future<void> _onTextAction(
    reader.ReaderTextAction action,
    reader.ReaderSelection selection,
  ) async {
    switch (action) {
      case reader.ReaderTextAction.copy:
        await Clipboard.setData(ClipboardData(text: selection.text));
        _message('已复制');
      case reader.ReaderTextAction.comment:
        final text = await showDialog<String>(
          context: context,
          builder: (_) => _ReaderNoteDialog(quote: selection.text),
        );
        if (text == null || text.trim().isEmpty || !mounted) return;
        final notes = await _comments.load(widget.book.id);
        notes.add(
          reader.Comment(
            chapterIndex: selection.chapterIndex,
            start: selection.start,
            end: selection.end,
            quote: selection.text,
            text: text.trim(),
            chapterTitle: selection.chapterTitle,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        await _comments.save(widget.book.id, notes);
        if (!mounted) return;
        _commentsRefresh.value++;
        _message('想法已保存到本地笔记');
      case reader.ReaderTextAction.query:
        final uri = Uri.https('www.baidu.com', '/s', {'wd': selection.text});
        try {
          if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
            _message('无法打开浏览器');
          }
        } on Object {
          _message('无法打开浏览器');
        }
      case reader.ReaderTextAction.share:
        final quote = '「${selection.text}」\n——${widget.book.name}';
        if (!mounted) return;
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('分享摘录', style: TextStyle(fontSize: 20)),
                  const SizedBox(height: 16),
                  Flexible(
                    child: SingleChildScrollView(child: SelectableText(quote)),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: quote));
                      if (context.mounted) Navigator.pop(context);
                      _message('摘录已复制，可以粘贴分享');
                    },
                    icon: const Icon(Icons.copy_outlined),
                    label: const Text('复制摘录'),
                  ),
                ],
              ),
            ),
          ),
        );
      case reader.ReaderTextAction.highlight:
        break; // Rendered and persisted by BookReader's underline store.
    }
  }

  Widget? _buildChapterError(
    BuildContext context,
    reader.ReaderTheme theme,
    Object error,
    Future<void> Function() retry,
  ) {
    if (error is! PlatformChapterLockedException) return null;
    final chapter = error.chapter;
    final canSubscribe = chapter.reason == 'pay' && chapter.price > 0;
    final needsLogin = chapter.reason == 'login';
    Future<void> refreshAccess() async {
      _controller.invalidateChapterErrors(
        (error) => error is PlatformChapterLockedException,
      );
      await retry();
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, color: theme.subTextColor, size: 32),
            const SizedBox(height: 16),
            Text(
              chapter.chapterTitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.textColor, fontSize: 18),
            ),
            const SizedBox(height: 12),
            Text(
              chapter.tip.isNotEmpty ? chapter.tip : '当前章节暂不可阅读',
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.subTextColor),
            ),
            const SizedBox(height: 20),
            if (canSubscribe || needsLogin)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.accentColor,
                ),
                onPressed: () => _subscription.unlockChapter(
                  context,
                  _api,
                  chapter,
                  refreshAccess,
                ),
                child: Text(
                  needsLogin ? '登录后阅读' : '订阅本章 · ${chapter.price} 金币',
                ),
              ),
            if (canSubscribe)
              TextButton(
                onPressed: () => _subscription.subscribeBook(
                  context,
                  _api,
                  chapter.bookId,
                  retry: refreshAccess,
                ),
                child: const Text('订阅全书 / 补订新增章节'),
              ),
            if (canSubscribe)
              TextButton.icon(
                onPressed: () => _subscription.subscribeChapterRange(
                  context,
                  _api,
                  chapter.bookId,
                  initialChapterId: chapter.chapterId,
                  retry: refreshAccess,
                ),
                icon: const Icon(Icons.format_list_numbered, size: 18),
                label: const Text('自定义连续章节范围'),
              ),
            TextButton(onPressed: retry, child: const Text('重新检查阅读权限')),
          ],
        ),
      ),
    );
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  ActivityPage? _visiblePage() {
    if (widget.book.sourceUrl != PlatformConfig.sourceUrl ||
        _controller.isMenuVisible ||
        _controller.isMenuPanelExpanded) {
      return null;
    }
    final position = _controller.position;
    if (position == null || position.isTitlePage || !_canSavePosition()) {
      return null;
    }
    final index = position.chapterIndex;
    final id = _platformChapterId(index);
    if (id == null ||
        id <= 0 ||
        _controller.chapterBody(index)?.isNotEmpty != true ||
        _source.chapters[index].id !=
            PlatformConfig.chapterKey(widget.book.id, id)) {
      return null;
    }
    return (kind: 'chapter', id: id);
  }

  @override
  Widget build(BuildContext context) => ActivitySurface(
    activity: _api.activity,
    page: _visiblePage,
    changes: _controller,
    child: _buildReader(context),
  );

  Widget _buildReader(BuildContext context) {
    final chapterId = widget.chapterId;
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_controller.isMenuVisible) {
          _controller.closeMenu();
          return;
        }
        unawaited(_close());
      },
      child: Scaffold(
        backgroundColor: _config.theme.paperColor,
        body: reader.BookReader(
          source: _source,
          controller: _controller,
          config: _config,
          progressStore: _progress,
          bookmarkStore: LocalReaderBookmarkStore(),
          underlineStore: LocalReaderUnderlineStore(),
          commentStore: _comments,
          commentsRefresh: _commentsRefresh,
          labels: reader.ReaderLabels.forLanguageCode('zh'),
          flipMenuTypes: ReaderPreferences.flipTypes,
          startChapter: widget.chapterIndex,
          resolveStartChapter: chapterId == null
              ? null
              : () {
                  final id = PlatformConfig.chapterKey(
                    widget.book.id,
                    chapterId,
                  );
                  final index = _source.chapters.indexWhere((c) => c.id == id);
                  if (index < 0) throw StateError('该章节已不在目录中');
                  return index;
                },
          startCharOffset: widget.startCharOffset,
          titlePageBuilder: _buildTitlePage,
          chapterErrorBuilder: _buildChapterError,
          showSystemBarsWithMenu: false,
          onTextAction: (action, selection) {
            unawaited(
              _onTextAction(
                action,
                selection,
              ).catchError((Object error) => _message('操作失败，请重试：$error')),
            );
          },
          paragraphCommentCounts: _paragraphCounts,
          paragraphCommentLabel: '段评',
          localNoteLabel: '笔记',
          onParagraphCommentTap: _supportsParagraphComments
              ? _openParagraphComments
              : null,
          onPositionChanged: _supportsParagraphComments
              ? _onPositionChanged
              : null,
          onClose: () => unawaited(_close()),
        ),
      ),
    );
  }
}

class _AddToShelfDialog extends StatelessWidget {
  const _AddToShelfDialog({required this.book, required this.readerTheme});

  final Book book;
  final reader.ReaderTheme readerTheme;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette(dark: readerTheme.isDark);
    final text = Theme.of(context).textTheme;
    final secondaryInk = Color.alphaBlend(
      readerTheme.textColor.withValues(alpha: 0.82),
      readerTheme.panelColor,
    );
    return AlertDialog(
      backgroundColor: readerTheme.panelColor,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      constraints: const BoxConstraints(maxWidth: 360),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      actionsPadding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      title: Text(
        '收藏这本书？',
        style: text.titleLarge?.copyWith(
          color: readerTheme.textColor,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: readerTheme.segActiveColor,
              border: Border.all(color: readerTheme.dividerColor),
              borderRadius: BorderRadius.circular(AppDimens.cardRadius),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: PicWidget(
                      book.coverUrl,
                      width: 42,
                      height: 56,
                      radius: 4,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      book.name.trim().isEmpty ? '未知书名' : book.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        color: readerTheme.textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '加入书架后，下次可以从这里继续读。',
            style: text.bodyMedium?.copyWith(color: secondaryInk),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: secondaryInk),
          child: const Text('暂不加入'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: palette.cta,
            foregroundColor: palette.onCta,
          ),
          child: const Text('加入书架'),
        ),
      ],
    );
  }
}

class _ReaderNoteDialog extends StatefulWidget {
  const _ReaderNoteDialog({required this.quote});
  final String quote;

  @override
  State<_ReaderNoteDialog> createState() => _ReaderNoteDialogState();
}

class _ReaderNoteDialogState extends State<_ReaderNoteDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('写下想法'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.quote, maxLines: 4, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            decoration: const InputDecoration(
              hintText: '想法保存在本机，可从目录里的笔记查看',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _text.text),
        child: const Text('保存'),
      ),
    ],
  );
}
