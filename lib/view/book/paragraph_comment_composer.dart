part of 'paragraph_comment_sheet.dart';

class _ParagraphCommentComposer extends StatefulWidget {
  const _ParagraphCommentComposer({
    required this.quote,
    required this.initialText,
    required this.onDraftChanged,
    required this.onSend,
  });

  final String quote;
  final String initialText;
  final ValueChanged<String> onDraftChanged;
  final Future<void> Function(String) onSend;

  @override
  State<_ParagraphCommentComposer> createState() =>
      _ParagraphCommentComposerState();
}

class _ParagraphCommentComposerState extends State<_ParagraphCommentComposer> {
  static const _limit = 200;
  static const _emoji = ['😊', '😂', '👍', '❤️', '✨', '😭'];

  late final _text = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.initialText,
      selection: TextSelection.collapsed(offset: widget.initialText.length),
    ),
  );
  bool _sending = false;
  bool _showEmoji = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _text.text.trim();
    if (_sending || content.isEmpty || content.runes.length > _limit) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.onSend(content);
      if (mounted) Navigator.of(context).pop();
    } on PlatformApiException catch (error) {
      if (!mounted) return;
      if (error.unauthorized || error.code == 409) {
        Navigator.of(context).pop(error);
      } else {
        setState(() {
          _error = error.message;
          _sending = false;
        });
      }
    }
  }

  void _insertEmoji(String emoji) {
    final value = _text.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final text = value.text.replaceRange(start, end, emoji);
    if (text.trim().runes.length > _limit) return;
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    widget.onDraftChanged(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: !_sending,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Material(
          color: colors.surface,
          shape: _panelShape,
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            bottom: keyboard == 0,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '写段评',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '收起编辑器',
                        onPressed: _sending
                            ? null
                            : () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  _ParagraphQuote(widget.quote, maxLines: 2),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _text,
                    autofocus: true,
                    readOnly: _sending,
                    minLines: 3,
                    maxLines: 4,
                    maxLength: _limit,
                    textInputAction: TextInputAction.newline,
                    onChanged: widget.onDraftChanged,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.4),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: _commentInsetColor(colors),
                      hintText: '说说你读到这里的感受…',
                      counterText: '',
                      contentPadding: const EdgeInsets.all(12),
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  if (_error case final message?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        message,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.error,
                        ),
                      ),
                    ),
                  if (_showEmoji)
                    Wrap(
                      children: [
                        for (final emoji in _emoji)
                          TextButton(
                            onPressed: _sending
                                ? null
                                : () => _insertEmoji(emoji),
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 21),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 4),
                  ListenableBuilder(
                    listenable: _text,
                    builder: (context, _) {
                      final length = _text.text.trim().runes.length;
                      return Row(
                        children: [
                          IconButton(
                            tooltip: _showEmoji ? '收起表情' : '添加表情',
                            icon: const Icon(
                              Icons.sentiment_satisfied_alt_rounded,
                            ),
                            isSelected: _showEmoji,
                            onPressed: _sending
                                ? null
                                : () =>
                                      setState(() => _showEmoji = !_showEmoji),
                          ),
                          const Spacer(),
                          Text(
                            '$length/$_limit',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: length > _limit
                                  ? colors.error
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 12),
                          FilledButton(
                            onPressed:
                                _sending || length == 0 || length > _limit
                                ? null
                                : _submit,
                            child: Text(_sending ? '发送中…' : '发送'),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
