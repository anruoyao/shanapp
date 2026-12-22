import 'dart:io';
import 'dart:ui' as ui;

import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> showStudioContractSheet(
  BuildContext context, {
  required PlatformAccount owner,
  required PlatformAuthorBook book,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AuthorStudioTheme(
      child: _StudioContractSheet(owner: owner, book: book),
    ),
  );
}

enum StudioWorkSettingsAction { edit, delete }

Future<StudioWorkSettingsAction?> showStudioWorkSettingsSheet(
  BuildContext context, {
  required PlatformAccount owner,
  required PlatformAuthorBook book,
  required List<PlatformAuthorCategory> categories,
}) async {
  final action = await showModalBottomSheet<StudioWorkSettingsAction>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AuthorStudioTheme(
      child: _StudioWorkSettingsSheet(
        owner: owner,
        book: book,
        categories: categories,
      ),
    ),
  );

  // A sheet result never carries through an account change that happened
  // while the route was waiting to close.
  if (!context.mounted || PlatformSession.account != owner) return null;
  return action;
}

abstract class _OwnedSheetState<T extends StatefulWidget> extends State<T> {
  PlatformAccount get owner;

  bool get _isCurrentOwner => owner == PlatformSession.account;

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_sessionChanged);
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (mounted) setState(() {});
  }
}

class _StudioWorkSettingsSheet extends StatefulWidget {
  const _StudioWorkSettingsSheet({
    required this.owner,
    required this.book,
    required this.categories,
  });

  final PlatformAccount owner;
  final PlatformAuthorBook book;
  final List<PlatformAuthorCategory> categories;

  @override
  State<_StudioWorkSettingsSheet> createState() =>
      _StudioWorkSettingsSheetState();
}

class _StudioWorkSettingsSheetState
    extends _OwnedSheetState<_StudioWorkSettingsSheet> {
  @override
  PlatformAccount get owner => widget.owner;

  Future<void> _showMore() async {
    if (!_isCurrentOwner) return;
    final result = await showModalBottomSheet<_MoreAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AuthorStudioTheme(
        child: _StudioMoreSheet(owner: owner, book: widget.book),
      ),
    );
    if (!mounted || !_isCurrentOwner) return;

    switch (result) {
      case _MoreAction.share:
        if (widget.book.status == 1) await _sharePoster();
        return;
      case _MoreAction.delete:
        if (widget.book.canDelete && _isCurrentOwner) {
          Navigator.of(context).pop(StudioWorkSettingsAction.delete);
        }
        return;
      case null:
        return;
    }
  }

  Future<void> _sharePoster() async {
    if (!mounted || !_isCurrentOwner || widget.book.status != 1) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AuthorStudioTheme(
        child: _StudioPosterShareDialog(owner: owner, book: widget.book),
      ),
    );
    if (!mounted || !_isCurrentOwner) return;
  }

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    final media = MediaQuery.of(context);
    final book = widget.book;
    final categoryName = widget.categories
        .where((category) => category.id == book.categoryId)
        .firstOrNull
        ?.name;
    final readingTags = <String>[
      if (book.appChannel == 1) '男频',
      if (book.appChannel == 2) '女频',
      if (categoryName != null && categoryName.trim().isNotEmpty)
        categoryName.trim(),
    ];
    final contentTags = book.tags
        .split(RegExp(r'[,，、]'))
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toList(growable: false);

    return Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: .96,
        widthFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: !_isCurrentOwner
              ? _OwnerChangedView(onClose: () => Navigator.of(context).pop())
              : Column(
                  children: [
                    _SettingsHeader(book: book),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                        children: [
                          Text(
                            '作品简介',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: palette.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            book.description.trim().isEmpty
                                ? '暂无简介'
                                : book.description.trim(),
                            style: TextStyle(
                              color: palette.ink,
                              height: 1.55,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (readingTags.isNotEmpty)
                            _SettingsTagRow(label: '阅读标签', tags: readingTags),
                          if (contentTags.isNotEmpty) ...[
                            if (readingTags.isNotEmpty)
                              const SizedBox(height: 12),
                            _SettingsTagRow(label: '内容标签', tags: contentTags),
                          ],
                          if (book.characters.isNotEmpty) ...[
                            const SizedBox(height: 17),
                            _SettingsInfoRow(
                              label: '主要角色',
                              value: book.characters.join('、'),
                            ),
                          ],
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Divider(height: 1, color: palette.line),
                          ),
                          Text(
                            '其他信息',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: palette.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 7),
                          _SettingsInfoRow(label: '书号', value: '${book.id}'),
                          _SettingsInfoRow(
                            label: '作品状态',
                            value: book.statusLabel,
                          ),
                          _SettingsInfoRow(
                            label: '签约状态',
                            value: book.contractStatusLabel,
                          ),
                          _SettingsInfoRow(
                            label: '作品进度',
                            value: book.completed ? '已完结' : '连载中',
                          ),
                          _SettingsInfoRow(
                            label: '作品字数',
                            value: '${book.wordCount} 字',
                          ),
                          _SettingsInfoRow(
                            label: '章节数',
                            value: '${book.chapterCount} 章',
                          ),
                          if (book.updateTime.isNotEmpty)
                            _SettingsInfoRow(
                              label: '最近更新',
                              value: book.updateTime,
                            ),
                          if (book.editorName.isNotEmpty)
                            _SettingsInfoRow(
                              label: '绑定编辑',
                              value: book.editorName,
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        8,
                        20,
                        media.padding.bottom + 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _PillAction(
                              label: '更多',
                              color: palette.inset,
                              foreground: palette.ink,
                              onPressed: _showMore,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _PillAction(
                              label: '修改信息',
                              color: book.canEdit
                                  ? Color.lerp(
                                      palette.surface,
                                      palette.accent,
                                      palette.isDark ? .24 : .16,
                                    )!
                                  : palette.inset,
                              foreground: book.canEdit
                                  ? palette.accent
                                  : palette.muted,
                              onPressed: book.canEdit
                                  ? () {
                                      if (_isCurrentOwner) {
                                        Navigator.of(
                                          context,
                                        ).pop(StudioWorkSettingsAction.edit);
                                      }
                                    }
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader({required this.book});

  final PlatformAuthorBook book;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 68, 0),
          child: SizedBox(
            height: 116,
            child: Row(
              children: [
                Transform.translate(
                  offset: const Offset(0, -36),
                  child: _SettingsCover(book: book),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      if (book.characters.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          '主角：${book.characters.join('、')}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.secondary,
                            fontSize: 14,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          top: 14,
          child: IconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            style: IconButton.styleFrom(
              backgroundColor: palette.inset,
              foregroundColor: palette.secondary,
              minimumSize: const Size(44, 44),
            ),
            icon: const Icon(Icons.close, size: 21),
          ),
        ),
      ],
    );
  }
}

class _SettingsCover extends StatelessWidget {
  const _SettingsCover({required this.book});

  final PlatformAuthorBook book;

  String get _status => switch (book.status) {
    1 => '已发布',
    2 => '审核中',
    0 => '未通过',
    _ => '状态未知',
  };

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return SizedBox(
      width: 76,
      height: 108,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: palette.scrim.withValues(alpha: .12),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: PicWidget(book.cover, width: 76, height: 108),
              ),
            ),
          ),
          Positioned(
            right: -5,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color.lerp(
                  palette.surface,
                  palette.accent,
                  palette.isDark ? .3 : .18,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(8),
                  bottomRight: Radius.circular(9),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Text(
                  _status,
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsTagRow extends StatelessWidget {
  const _SettingsTagRow({required this.label, required this.tags});

  final String label;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 76,
          child: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(label, style: TextStyle(color: palette.secondary)),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 7,
            children: [
              for (final tag in tags)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.inset,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 6,
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(color: palette.ink, fontSize: 13),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsInfoRow extends StatelessWidget {
  const _SettingsInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: TextStyle(color: palette.secondary)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: palette.ink,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PillAction extends StatelessWidget {
  const _PillAction({
    required this.label,
    required this.color,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

enum _MoreAction { share, delete }

class _StudioMoreSheet extends StatefulWidget {
  const _StudioMoreSheet({required this.owner, required this.book});

  final PlatformAccount owner;
  final PlatformAuthorBook book;

  @override
  State<_StudioMoreSheet> createState() => _StudioMoreSheetState();
}

class _StudioMoreSheetState extends _OwnedSheetState<_StudioMoreSheet> {
  @override
  PlatformAccount get owner => widget.owner;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    final canShare = widget.book.status == 1;
    final canDelete = widget.book.canDelete;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(27)),
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 12 + bottomInset),
          child: !_isCurrentOwner
              ? _OwnerChangedView(
                  compact: true,
                  onClose: () => Navigator.of(context).pop(),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MoreRow(
                      icon: Icons.open_in_new_rounded,
                      label: '作品海报分享',
                      hint: canShare ? null : '作品发布后可分享',
                      foreground: canShare ? palette.ink : palette.muted,
                      onTap: canShare
                          ? () => Navigator.of(context).pop(_MoreAction.share)
                          : null,
                    ),
                    Divider(height: 1, color: palette.line),
                    _MoreRow(
                      icon: Icons.delete_outline,
                      label: '删除作品',
                      hint: canDelete ? null : widget.book.deleteLockReason,
                      foreground: canDelete ? palette.danger : palette.muted,
                      onTap: canDelete
                          ? () => Navigator.of(context).pop(_MoreAction.delete)
                          : null,
                    ),
                    const SizedBox(height: 14),
                    _PillAction(
                      label: '取消',
                      color: palette.inset,
                      foreground: palette.ink,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({
    required this.icon,
    required this.label,
    required this.foreground,
    required this.onTap,
    this.hint,
  });

  final IconData icon;
  final String label;
  final Color foreground;
  final VoidCallback? onTap;
  final String? hint;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: label,
    hint: hint,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 66),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(
            children: [
              Icon(icon, color: foreground, size: 23),
              const SizedBox(width: 17),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (hint != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        hint!,
                        style: TextStyle(color: foreground, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StudioPosterShareDialog extends StatefulWidget {
  const _StudioPosterShareDialog({required this.owner, required this.book});

  final PlatformAccount owner;
  final PlatformAuthorBook book;

  @override
  State<_StudioPosterShareDialog> createState() =>
      _StudioPosterShareDialogState();
}

class _StudioPosterShareDialogState
    extends _OwnedSheetState<_StudioPosterShareDialog> {
  final GlobalKey _posterKey = GlobalKey();
  bool _sharing = false;

  @override
  PlatformAccount get owner => widget.owner;

  Future<void> _share() async {
    if (!_isCurrentOwner || _sharing || widget.book.status != 1) return;
    setState(() => _sharing = true);
    ui.Image? image;
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_isCurrentOwner) return;
      final renderObject = _posterKey.currentContext?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        throw StateError('作品海报尚未完成渲染');
      }
      image = await renderObject.toImage(pixelRatio: 3);
      if (!mounted || !_isCurrentOwner) return;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('海报图片生成失败');
      if (!mounted || !_isCurrentOwner) return;

      final directory = await getTemporaryDirectory();
      if (!mounted || !_isCurrentOwner) return;
      final file = File('${directory.path}/shbook-work-${widget.book.id}.png');
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      if (!mounted || !_isCurrentOwner) return;
      await SharePlus.instance.share(
        ShareParams(
          title: widget.book.title,
          text: '在山海书盟阅读《${widget.book.title}》',
          files: [XFile(file.path, mimeType: 'image/png')],
        ),
      );
      if (!mounted || !_isCurrentOwner) return;
    } catch (error) {
      if (mounted && _isCurrentOwner) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('海报分享失败：$error')));
      }
    } finally {
      image?.dispose();
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return AlertDialog(
      backgroundColor: palette.surface,
      title: const Text('作品海报'),
      content: !_isCurrentOwner
          ? const Text('账号已切换，分享已取消。')
          : RepaintBoundary(
              key: _posterKey,
              child: Container(
                width: 250,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: palette.line),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: PicWidget(
                        widget.book.cover,
                        width: 108,
                        height: 144,
                        radius: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${widget.book.wordCount} 字 · ${widget.book.chapterCount} 章 · ${widget.book.completed ? '完结' : '连载中'}',
                      style: TextStyle(color: palette.secondary),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      widget.book.description.trim().isEmpty
                          ? '山海书盟 · 与你共读'
                          : widget.book.description.trim(),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.secondary, height: 1.5),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '山海书盟 · 发现好故事',
                      style: TextStyle(color: palette.accent, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _isCurrentOwner && !_sharing ? _share : null,
          icon: _sharing
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.share_outlined),
          label: const Text('分享'),
        ),
      ],
    );
  }
}

class _StudioContractSheet extends StatefulWidget {
  const _StudioContractSheet({required this.owner, required this.book});

  final PlatformAccount owner;
  final PlatformAuthorBook book;

  @override
  State<_StudioContractSheet> createState() => _StudioContractSheetState();
}

class _StudioContractSheetState extends _OwnedSheetState<_StudioContractSheet> {
  @override
  PlatformAccount get owner => widget.owner;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    final book = widget.book;
    final known = const {
      'none',
      'pending_author',
      'pending_editor',
      'signed',
      'legacy_signed',
      'cancelled',
      'rejected',
    }.contains(book.contractStatus);
    final signed =
        book.signed ||
        book.contractStatus == 'signed' ||
        book.contractStatus == 'legacy_signed';
    final pending =
        book.contractStatus == 'pending_author' ||
        book.contractStatus == 'pending_editor';
    final hasCoverAndDescription =
        book.cover.trim().isNotEmpty && book.description.trim().isNotEmpty;
    final bookConditionsMet =
        book.status == 1 && book.wordCount >= 10000 && hasCoverAndDescription;
    final title = signed
        ? '已签约'
        : pending
        ? (book.contractStatus == 'pending_editor' ? '等待编辑确认' : '等待作者确认')
        : !known
        ? '签约状态暂不可用'
        : book.contractStatus == 'cancelled'
        ? '签约已取消'
        : book.contractStatus == 'rejected'
        ? '签约申请未通过'
        : bookConditionsMet
        ? '作品条件已满足'
        : '暂未达到签约申请条件';
    final message = signed
        ? '作品签约状态正常；后续更新请遵循平台与编辑的相关安排。'
        : pending
        ? '作品已进入签约流程，请等待${book.contractStatus == 'pending_editor' ? '编辑' : '作者'}确认。'
        : !known
        ? '目前无法确认作品的签约状态，请稍后刷新或联系绑定编辑核实。'
        : book.contractStatus == 'cancelled'
        ? '当前签约约定已取消。如需进一步了解，请联系绑定编辑。'
        : book.contractStatus == 'rejected'
        ? '当前申请未通过。如需了解原因和后续安排，请联系绑定编辑。'
        : book.status != 1
        ? '作品发布后方可申请签约；当前作品状态为${book.statusLabel}。'
        : book.wordCount < 10000
        ? '作品字数需达到 1 万字。当前 ${book.wordCount} 字；达到平台条件后可进一步咨询签约申请。'
        : !hasCoverAndDescription
        ? '申请签约还需提供作品封面和简介。请补全缺少的信息后联系绑定编辑。'
        : '作品已满足发布、字数、封面和简介条件。作者实名资料及最终申请资格仍需由平台确认。';

    return Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: .58,
        widthFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.inset,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: !_isCurrentOwner
              ? _OwnerChangedView(onClose: () => Navigator.of(context).pop())
              : SafeArea(
                  top: false,
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      18,
                      5,
                      18,
                      MediaQuery.paddingOf(context).bottom + 10,
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 48,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                '签约管理',
                                style: TextStyle(
                                  color: palette.ink,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: IconButton(
                                  tooltip: '关闭',
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const Icon(Icons.close),
                                  style: IconButton.styleFrom(
                                    foregroundColor: palette.secondary,
                                    backgroundColor: palette.surface,
                                    minimumSize: const Size(44, 44),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: ListView(
                            padding: EdgeInsets.zero,
                            children: [
                              _ContractCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      book.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.ink,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          signed
                                              ? Icons.verified_outlined
                                              : pending
                                              ? Icons.pending_outlined
                                              : known
                                              ? Icons.handshake_outlined
                                              : Icons.info_outline,
                                          size: 21,
                                          color: signed
                                              ? palette.accent
                                              : palette.secondary,
                                        ),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                title,
                                                style: TextStyle(
                                                  color: palette.ink,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 5),
                                              Text(
                                                message,
                                                style: TextStyle(
                                                  color: palette.secondary,
                                                  height: 1.45,
                                                ),
                                              ),
                                              if (book
                                                  .editorName
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 9),
                                                Text(
                                                  '绑定编辑：${book.editorName}',
                                                  style: TextStyle(
                                                    color: palette.secondary,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              _ContractCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '签约说明',
                                      style: TextStyle(
                                        color: palette.ink,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    _ContractRequirement(
                                      label: '作品已发布',
                                      value: book.status == 1
                                          ? '已满足'
                                          : book.statusLabel,
                                      met: book.status == 1,
                                    ),
                                    _ContractRequirement(
                                      label: '作品字数',
                                      value: '${book.wordCount} / 10000 字',
                                      met: book.wordCount >= 10000,
                                    ),
                                    _ContractRequirement(
                                      label: '封面与简介',
                                      value: hasCoverAndDescription
                                          ? '已提供'
                                          : '需要补全',
                                      met: hasCoverAndDescription,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      '作者实名资料还需包含真实姓名、身份证和手机号。本页只展示现有作品状态与条件；当前 App 不提供签约申请操作，请联系绑定编辑办理。',
                                      style: TextStyle(
                                        color: palette.secondary,
                                        height: 1.45,
                                        fontSize: 12,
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
                  ),
                ),
        ),
      ),
    );
  }
}

class _ContractCard extends StatelessWidget {
  const _ContractCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: StudioPalette.of(context).surface,
      borderRadius: BorderRadius.circular(20),
    ),
    child: child,
  );
}

class _ContractRequirement extends StatelessWidget {
  const _ContractRequirement({
    required this.label,
    required this.value,
    required this.met,
  });

  final String label;
  final String value;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle_outline : Icons.radio_button_unchecked,
            size: 18,
            color: met ? palette.accent : palette.muted,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(label, style: TextStyle(color: palette.ink)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: met ? palette.accent : palette.secondary,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnerChangedView extends StatelessWidget {
  const _OwnerChangedView({required this.onClose, this.compact = false});

  final VoidCallback onClose;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, compact ? 14 : 34, 24, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '账号已切换',
            style: TextStyle(
              color: palette.ink,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '为保护作品信息，请关闭此窗口后重新打开。',
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.secondary),
          ),
          const SizedBox(height: 14),
          _PillAction(
            label: '关闭',
            color: palette.inset,
            foreground: palette.ink,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
