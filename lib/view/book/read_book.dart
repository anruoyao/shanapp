import 'dart:async';

import 'package:book/common/app_log.dart';
import 'package:book/common/local_store.dart';
import 'package:book/entity/book.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/reader/reader_preferences.dart';
import 'package:book/reader/sample_reader_content.dart';
import 'package:book/store/providers.dart';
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
  });

  final Book book;
  final bool reading;

  /// 起始章节索引；为空时按已保存的阅读进度打开。
  final int? chapterIndex;

  @override
  ConsumerState<ReadBook> createState() => _ReadBookState();
}

class _ReadBookState extends ConsumerState<ReadBook> {
  final _controller = reader.BookReaderController();
  final _commentsRefresh = ValueNotifier<int>(0);
  final _comments = LocalReaderCommentStore();
  late final reader.ReaderConfig _config;
  late final PlatformBookSource _source;
  late final PlatformReaderProgressStore _progress;
  Timer? _settingsTimer;
  bool _closing = false;
  bool _canPop = false;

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
      canSave: () => _controller.isReady,
      onSaved: (progress) {
        if (mounted) shelf.updReadBookProcess(progress);
      },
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
    final position = _controller.position;
    if (_controller.isReady && position != null) {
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
      if (_controller.isReady && position != null) {
        await _progress.save(widget.book.id, position);
      }
      await _progress.flush();
      await _saveSettings();
      if (!mounted) return;
      final shelf = ref.read(shelfModelProvider);
      if (!shelf.isOnShelf(widget.book.id)) {
        final add = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('加入书架'),
            content: const Text('将本书加入书架，下次可以继续阅读。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('暂不加入'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('加入书架'),
              ),
            ],
          ),
        );
        if (add == null || !mounted) return;
        if (add) {
          await shelf.modifyShelf(_source.book);
        } else {
          // Stop dispose/lifecycle writes before removing the temporary row.
          _progress.enabled = false;
          await ref.read(readerBookRepositoryProvider).delete(widget.book.id);
          await SpUtil.remove(
            PlatformReaderProgressStore.keyFor(widget.book.id),
          );
        }
      }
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

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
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
          startChapter: widget.chapterIndex,
          showSystemBarsWithMenu: false,
          onTextAction: (action, selection) {
            unawaited(
              _onTextAction(
                action,
                selection,
              ).catchError((Object error) => _message('操作失败，请重试：$error')),
            );
          },
          onClose: () => unawaited(_close()),
        ),
      ),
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
