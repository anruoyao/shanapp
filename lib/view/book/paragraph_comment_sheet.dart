import 'dart:async';

import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_paragraph_comments.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/login_page.dart';
import 'package:flutter/material.dart';

const publishedParagraphMismatch = '本章正文已有更新，请刷新正文后重新选择段落';

class ParagraphCommentSheet extends StatefulWidget {
  const ParagraphCommentSheet({
    super.key,
    required this.api,
    required this.chapterId,
    required this.quote,
    required this.resolveParagraph,
    required this.onPosted,
    required this.onStale,
    this.onRefreshChapter,
  });

  final PlatformApi api;
  final int chapterId;
  final String quote;
  final Future<PlatformParagraph> Function() resolveParagraph;
  final VoidCallback onPosted;
  final VoidCallback onStale;
  final Future<void> Function()? onRefreshChapter;

  @override
  State<ParagraphCommentSheet> createState() => _ParagraphCommentSheetState();
}

class _ParagraphCommentSheetState extends State<ParagraphCommentSheet> {
  final _draft = TextEditingController();
  final _scroll = ScrollController();
  final _items = <PlatformParagraphComment>[];
  PlatformParagraph? _paragraph;
  int? _before;
  String? _loadError;
  String? _postError;
  bool _loading = false;
  bool _posting = false;
  bool _stale = false;
  bool _needsLogin = !PlatformSession.isLoggedIn;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _draft.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool older = false}) async {
    if (_loading || _posting) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final paragraph = _paragraph ?? await widget.resolveParagraph();
      if (!mounted) return;
      final page = await widget.api.paragraphComments(
        widget.chapterId,
        paragraph,
        before: older ? _before : null,
      );
      if (!mounted) return;
      if (!older) _items.clear();
      _items.addAll(page.comments);
      _before = page.nextBefore;
      _paragraph = paragraph;
    } on PlatformApiException catch (error) {
      if (mounted) {
        _loadError = error.message;
        if (error.code == 409) _markStale();
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signIn() async {
    final signedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );
    if (!mounted || signedIn != true) return;
    setState(() {
      _needsLogin = false;
      _postError = null;
    });
    if (_paragraph == null) await _load();
  }

  Future<void> _post() async {
    final paragraph = _paragraph;
    final text = _draft.text.trim();
    if (_posting || _loading || paragraph == null || text.isEmpty) return;
    setState(() {
      _posting = true;
      _postError = null;
    });
    try {
      final comment = await widget.api.postParagraphComment(
        widget.chapterId,
        paragraph,
        text,
      );
      widget.onPosted();
      if (!mounted) return;
      _draft.clear();
      FocusManager.instance.primaryFocus?.unfocus();
      if (_items.every((item) => item.id != comment.id)) {
        _items.insert(0, comment);
      }
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } on PlatformApiException catch (error) {
      if (!mounted) return;
      _postError = error.message;
      if (error.unauthorized) _needsLogin = true;
      if (error.code == 409) _markStale();
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  void _markStale() {
    _paragraph = null;
    _stale = true;
    _items.clear();
    _before = null;
    _postError = null;
    _loadError = publishedParagraphMismatch;
    widget.onStale();
  }

  Future<void> _refreshChapter() async {
    final refresh = widget.onRefreshChapter;
    if (refresh == null || _loading) return;
    setState(() => _loading = true);
    try {
      await refresh();
      if (mounted) Navigator.pop(context);
    } on PlatformApiException catch (error) {
      _loadError = error.message;
    } catch (_) {
      _loadError = '正文刷新失败，请重试';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      duration: const Duration(milliseconds: 150),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('段落评论', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              widget.quote,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            const Divider(height: 20),
            Expanded(child: _commentList()),
            if (_postError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _postError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (_needsLogin && _paragraph != null)
              TextButton(onPressed: _signIn, child: const Text('登录后评论'))
            else if (!_needsLogin && _paragraph != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _draft,
                      enabled: !_posting,
                      minLines: 1,
                      maxLines: 2,
                      maxLength: 200,
                      decoration: const InputDecoration(
                        hintText: '写一条评论',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ListenableBuilder(
                    listenable: _draft,
                    builder: (context, child) => FilledButton(
                      onPressed:
                          _loading || _posting || _draft.text.trim().isEmpty
                          ? null
                          : _post,
                      child: Text(_posting ? '发送中' : '发送'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _commentList() {
    if (_items.isEmpty) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_loadError != null) {
        return Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!, textAlign: TextAlign.center),
                if (_stale)
                  if (widget.onRefreshChapter != null)
                    TextButton(
                      onPressed: _refreshChapter,
                      child: const Text('刷新正文'),
                    )
                  else
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('返回阅读'),
                    )
                else
                  TextButton(onPressed: _load, child: const Text('重试')),
              ],
            ),
          ),
        );
      }
      return const Center(child: Text('这段还没有评论'));
    }
    final theme = Theme.of(context);
    return ListView.builder(
      controller: _scroll,
      itemCount: _items.length + 1,
      itemBuilder: (context, index) {
        if (index == _items.length) {
          if (_before == null) return const SizedBox.shrink();
          return TextButton(
            onPressed: _loading ? null : () => _load(older: true),
            child: Text(_loadError ?? (_loading ? '加载中' : '加载更多评论')),
          );
        }
        final item = _items[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.author, style: theme.textTheme.labelLarge),
              Text(item.text),
              const SizedBox(height: 4),
              Text(item.createdAt, style: theme.textTheme.bodySmall),
            ],
          ),
        );
      },
    );
  }
}
