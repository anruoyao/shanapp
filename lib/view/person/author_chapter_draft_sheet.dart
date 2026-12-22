import 'package:book/view/person/author_chapter_draft_store.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:flutter/material.dart';

/// Presents saved drafts using a bottom sheet instead of an anchored menu.
///
/// When [reminderOnly] is true, only unmuted drafts should be supplied and the
/// sheet offers the same per-draft "don't remind" behavior as the writer web
/// editor. Muting never deletes the draft.
Future<AuthorChapterDraft?> showAuthorChapterDraftSheet(
  BuildContext context, {
  required List<AuthorChapterDraft> drafts,
  required bool reminderOnly,
  required Future<void> Function(AuthorChapterDraft draft, bool muted) onMute,
}) => showModalBottomSheet<AuthorChapterDraft>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: StudioPalette.of(context).surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  builder: (context) => _AuthorChapterDraftSheet(
    drafts: drafts,
    reminderOnly: reminderOnly,
    onMute: onMute,
  ),
);

class _AuthorChapterDraftSheet extends StatefulWidget {
  const _AuthorChapterDraftSheet({
    required this.drafts,
    required this.reminderOnly,
    required this.onMute,
  });

  final List<AuthorChapterDraft> drafts;
  final bool reminderOnly;
  final Future<void> Function(AuthorChapterDraft draft, bool muted) onMute;

  @override
  State<_AuthorChapterDraftSheet> createState() =>
      _AuthorChapterDraftSheetState();
}

class _AuthorChapterDraftSheetState extends State<_AuthorChapterDraftSheet> {
  late List<AuthorChapterDraft> _drafts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _drafts = List.of(widget.drafts);
  }

  Future<void> _toggleReminder(AuthorChapterDraft draft) async {
    final next = !draft.muted;
    setState(() => _error = null);
    try {
      await widget.onMute(draft, next);
      if (!mounted) return;
      if (widget.reminderOnly && next) {
        setState(
          () => _drafts.removeWhere(
            (item) => item.storageKey == draft.storageKey,
          ),
        );
        if (_drafts.isEmpty) Navigator.of(context).pop();
      } else {
        setState(() {
          _drafts = [
            for (final item in _drafts)
              if (item.storageKey == draft.storageKey)
                item.copyWith(muted: next)
              else
                item,
          ];
        });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = '提醒设置保存失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 14, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.reminderOnly ? '继续写作？' : '章节草稿箱',
                          style: TextStyle(
                            color: p.ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.reminderOnly
                              ? '这部作品还有未提交的草稿。'
                              : '草稿随账号同步，并保留本机恢复副本。',
                          style: TextStyle(color: p.secondary, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(_error!, style: TextStyle(color: p.danger)),
                ),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                itemCount: _drafts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final draft = _drafts[index];
                  return _DraftCard(
                    draft: draft,
                    showReminderAction: true,
                    onContinue: () => Navigator.of(context).pop(draft),
                    onToggleReminder: () => _toggleReminder(draft),
                  );
                },
              ),
            ),
            if (widget.reminderOnly)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.edit_note_outlined),
                      label: const Text('另写新章节'),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({
    required this.draft,
    required this.showReminderAction,
    required this.onContinue,
    required this.onToggleReminder,
  });

  final AuthorChapterDraft draft;
  final bool showReminderAction;
  final VoidCallback onContinue;
  final VoidCallback onToggleReminder;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 13, 13),
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  draft.title.trim().isEmpty ? '未命名章节' : draft.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (draft.muted)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.inset,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '已静音',
                    style: TextStyle(color: p.secondary, fontSize: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            draft.preview.isEmpty ? '暂无正文预览' : draft.preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.secondary, height: 1.45, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(
            '${draft.serverRevision > 0 ? '已同步到账号' : '仅本机保存'} · ${draft.savedAtLabel}',
            style: TextStyle(color: p.muted, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (showReminderAction)
                TextButton(
                  onPressed: onToggleReminder,
                  child: Text(draft.muted ? '恢复提醒' : '不再提醒'),
                ),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: onContinue,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('继续写作'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
